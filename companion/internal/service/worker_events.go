package service

import (
	"context"
	"database/sql"
	"encoding/json"
	"log"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"time"
)

const (
	workCopy        = "copy"
	workDataset     = "dataset"
	workEdit        = "mediaEdit"
	workArchive     = "archive"
	workEncode      = "archive-encode"
	workDiscover    = "archive-discover"
	workMirrors     = "archive-mirrors"
	workThumbnails  = "thumbnails"
	workMaintenance = "maintenance"
	workNotice      = "work.notify"
)

type workerEvents struct {
	mu        sync.Mutex
	channels  map[string]chan struct{}
	running   atomic.Bool
	mirrorMu  sync.Mutex
	mirrors   map[string][32]byte
	peerBoot  string
	peerState string
}

func (s *Service) observeWorkerPeer(value protectionSyncSnapshot) {
	w := s.events()
	w.mirrorMu.Lock()
	changed := w.peerBoot != value.Boot || w.peerState != value.State
	if w.peerBoot != value.Boot {
		w.mirrors = nil
	}
	w.peerBoot, w.peerState = value.Boot, value.State
	w.mirrorMu.Unlock()
	if changed {
		w.notify(workMirrors, workDiscover, workArchive, workEncode)
	}
}

func (s *Service) events() *workerEvents {
	s.workInit.Do(func() {
		if s.work == nil {
			s.work = &workerEvents{channels: make(map[string]chan struct{})}
		}
	})
	return s.work
}

func (w *workerEvents) listen(kind string) <-chan struct{} {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.channels[kind] == nil {
		w.channels[kind] = make(chan struct{})
	}
	return w.channels[kind]
}

func (w *workerEvents) notify(kinds ...string) {
	w.mu.Lock()
	defer w.mu.Unlock()
	if len(kinds) == 0 {
		for kind, ch := range w.channels {
			close(ch)
			w.channels[kind] = make(chan struct{})
		}
		return
	}
	for _, kind := range kinds {
		if ch := w.channels[kind]; ch != nil {
			close(ch)
			w.channels[kind] = make(chan struct{})
		}
	}
}

// The database remains the durable queue. The empty private marker also wakes
// another API sharing this state directory; startup always scans persisted work.
func (s *Service) recordsChanged(kind string) {
	w := s.events()
	switch kind {
	case "copy":
		w.notify(workCopy, workMaintenance)
	case "dataset":
		w.notify(workDataset)
	case mediaEditKind:
		w.notify(workEdit)
	case archiveTaskKind:
		w.notify(workArchive, workEncode)
	case "archiveLink", "archivePolicy":
		w.notify(workMirrors, workDiscover, workArchive, workEncode, workThumbnails)
	case "trash":
		w.notify(workMaintenance, workArchive)
	default:
		return
	}
	if !w.running.Load() || s.config.State == "" {
		return
	}
	path := filepath.Join(s.config.State, workNotice)
	now := time.Now()
	err := os.Chtimes(path, now, now)
	if os.IsNotExist(err) {
		var f *os.File
		f, err = os.OpenFile(path, os.O_CREATE|os.O_RDONLY, 0600)
		if err == nil {
			err = f.Close()
		}
	}
	if err != nil {
		log.Print("Worker notification failed; check private state directory permissions: ", err)
	}
}

func waitWork(ctx context.Context, changed <-chan struct{}, due time.Time) {
	if due.IsZero() {
		select {
		case <-ctx.Done():
		case <-changed:
		}
		return
	}
	timer := time.NewTimer(max(0, time.Until(due)))
	defer timer.Stop()
	select {
	case <-ctx.Done():
	case <-changed:
	case <-timer.C:
	}
}

type workerLeaseKey struct{}
type workerLease struct {
	conn    *sql.Conn
	cancel  context.CancelFunc
	active  atomic.Int64
	changed chan struct{}
}

func (w *workerLease) signal() {
	select {
	case w.changed <- struct{}{}:
	default:
	}
}
func (w *workerLease) probe(ctx context.Context) bool {
	probe, stop := context.WithTimeout(ctx, 5*time.Second)
	err := w.conn.PingContext(probe)
	stop()
	if err != nil {
		w.cancel()
		return false
	}
	return true
}

// A reserved advisory-lock connection stays open while idle. Validate it before
// dispatch and monitor it during active work, without an idle SQL heartbeat.
func (w *workerLease) monitor(ctx context.Context) {
	timer := time.NewTimer(time.Hour)
	timer.Stop()
	defer timer.Stop()
	var tick <-chan time.Time
	for {
		select {
		case <-ctx.Done():
			return
		case <-w.changed:
			if w.active.Load() == 0 {
				timer.Stop()
				tick = nil
			} else if tick == nil {
				timer.Reset(time.Second)
				tick = timer.C
			}
		case <-tick:
			tick = nil
			if w.active.Load() > 0 {
				if !w.probe(ctx) {
					return
				}
				timer.Reset(time.Second)
				tick = timer.C
			}
		}
	}
}

func workerPass(ctx context.Context, pass func() time.Time) (time.Time, bool) {
	if ctx.Err() != nil {
		return time.Time{}, false
	}
	if w, ok := ctx.Value(workerLeaseKey{}).(*workerLease); ok {
		if !w.probe(ctx) {
			return time.Time{}, false
		}
		w.active.Add(1)
		w.signal()
		defer func() { w.active.Add(-1); w.signal() }()
	}
	return pass(), true
}

func (s *Service) runWorker(ctx context.Context, kind string, pass func(context.Context) time.Time) {
	for ctx.Err() == nil {
		// Subscribe before reading durable state so a concurrent commit cannot
		// be lost between the empty-queue check and sleeping.
		changed := s.events().listen(kind)
		due, ok := workerPass(ctx, func() time.Time { return pass(ctx) })
		if !ok {
			return
		}
		waitWork(ctx, changed, due)
	}
}

func sooner(a, b time.Time) time.Time {
	if b.IsZero() || !a.IsZero() && a.Before(b) {
		return a
	}
	return b
}

func (s *Service) jobDeadline(kind string) time.Time {
	rows, err := s.records(kind)
	if err != nil {
		return time.Now().Add(5 * time.Second)
	}
	var due time.Time
	for _, raw := range rows {
		var j struct {
			State string `json:"state"`
			Next  int64  `json:"next"`
		}
		if json.Unmarshal(raw, &j) != nil {
			continue
		}
		pending := false
		switch kind {
		case mediaEditKind:
			pending = j.State != "completed" && j.State != "failed"
		case "dataset":
			pending = j.State == "queued" || j.State == "processing"
		case "copy":
			pending = j.State == "queued" || j.State == "preparing" || j.State == "running" || j.State == "discovering" || j.State == "waiting"
		}
		if pending {
			due = sooner(due, time.Unix(j.Next, 0))
		}
	}
	return due
}
