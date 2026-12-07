package service

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"io"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"
)

type quietConnector struct {
	queries, pings, opens atomic.Int64
	lost                  atomic.Bool
}
type quietDriver struct{ c *quietConnector }
type quietConn struct{ c *quietConnector }
type quietRows struct{}

func (c *quietConnector) Driver() driver.Driver { return quietDriver{c} }
func (c *quietConnector) Connect(context.Context) (driver.Conn, error) {
	c.opens.Add(1)
	return quietConn{c}, nil
}
func (d quietDriver) Open(string) (driver.Conn, error)  { return quietConn{d.c}, nil }
func (c quietConn) Prepare(string) (driver.Stmt, error) { return nil, errors.New("unexpected prepare") }
func (c quietConn) Close() error                        { return nil }
func (c quietConn) Begin() (driver.Tx, error)           { return nil, errors.New("unexpected transaction") }
func (c quietConn) Ping(context.Context) error {
	c.c.pings.Add(1)
	if c.c.lost.Load() {
		return driver.ErrBadConn
	}
	return nil
}
func (c quietConn) QueryContext(context.Context, string, []driver.NamedValue) (driver.Rows, error) {
	c.c.queries.Add(1)
	return quietRows{}, nil
}
func (quietRows) Columns() []string         { return []string{"id", "body"} }
func (quietRows) Close() error              { return nil }
func (quietRows) Next([]driver.Value) error { return io.EOF }

func TestIdleWorkersStopDatabaseQueriesAndLeasePings(t *testing.T) {
	state := t.TempDir()
	synctest.Test(t, func(t *testing.T) {
		connector := &quietConnector{}
		db := sql.OpenDB(connector)
		db.SetMaxOpenConns(5)
		db.SetMaxIdleConns(5)
		defer db.Close()
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		lease, err := db.Conn(ctx)
		if err != nil {
			t.Fatal(err)
		}
		defer lease.Close()
		s := &Service{db: db, config: Config{State: state, Filesystem: FilesystemConfig{Enabled: true}}, vaults: &vaultManager{}}
		done := make(chan struct{})
		go func() { defer close(done); s.loop(ctx, lease) }()
		time.Sleep(11 * time.Second)
		synctest.Wait()
		queries, pings := connector.queries.Load(), connector.pings.Load()
		if queries == 0 || pings == 0 {
			t.Fatal("fixture did not perform startup work", queries, pings)
		}
		time.Sleep(6 * time.Hour)
		synctest.Wait()
		if connector.queries.Load() != queries || connector.pings.Load() != pings {
			t.Fatal("empty workers still issue SQL/lease pings", queries, connector.queries.Load(), pings, connector.pings.Load())
		}
		s.recordsChanged("copy")
		synctest.Wait()
		if connector.queries.Load() <= queries {
			t.Fatal("committed operation did not wake queue")
		}
		queries, pings = connector.queries.Load(), connector.pings.Load()
		time.Sleep(time.Hour)
		synctest.Wait()
		if connector.queries.Load() != queries || connector.pings.Load() != pings {
			t.Fatal("worker did not return to sleep")
		}
		connector.lost.Store(true)
		s.recordsChanged("copy")
		synctest.Wait()
		select {
		case <-done:
		default:
			t.Fatal("lost lease did not stop all elected workers")
		}
		if connector.queries.Load() != queries {
			t.Fatal("dispatched work on an invalid lease")
		}
	})
}

func TestWorkerNotificationCannotBeLostDuringDispatch(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		s := &Service{}
		var calls atomic.Int64
		var retry atomic.Bool
		go s.runWorker(ctx, workCopy, func(context.Context) time.Time {
			n := calls.Add(1)
			if n == 1 {
				s.recordsChanged("copy")
			}
			if retry.Load() {
				retry.Store(false)
				return time.Now().Add(10 * time.Minute)
			}
			return time.Time{}
		})
		synctest.Wait()
		if calls.Load() != 2 {
			t.Fatal("commit during pass was lost", calls.Load())
		}
		time.Sleep(24 * time.Hour)
		synctest.Wait()
		if calls.Load() != 2 {
			t.Fatal("idle polling", calls.Load())
		}
		retry.Store(true)
		s.recordsChanged("copy")
		synctest.Wait()
		time.Sleep(9 * time.Minute)
		synctest.Wait()
		if calls.Load() != 3 {
			t.Fatal("retry ran before its deadline", calls.Load())
		}
		time.Sleep(time.Minute)
		synctest.Wait()
		if calls.Load() != 4 {
			t.Fatal("pending deadline was lost", calls.Load())
		}
	})
}

func TestNativeWorkerEventsIgnoreReadsAndTrackDirectoryMoves(t *testing.T) {
	root, state := t.TempDir(), t.TempDir()
	file := filepath.Join(root, "existing.txt")
	if err := os.WriteFile(file, []byte("fixture"), 0600); err != nil {
		t.Fatal(err)
	}
	s := &Service{config: Config{State: state, Roots: []Root{{Name: "disk", Path: root}}}}
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan error, 1)
	changed := s.events().listen(workDiscover)
	go func() { done <- s.workerFileEvents(ctx) }()
	t.Cleanup(func() {
		cancel()
		select {
		case <-done:
		case <-time.After(time.Second):
			t.Error("file event watcher did not cancel")
		}
	})
	await := func(ch <-chan struct{}) {
		t.Helper()
		select {
		case <-ch:
		case <-time.After(2 * time.Second):
			t.Fatal("missing native change notification")
		}
	}
	await(changed)
	changed = s.events().listen(workDiscover)
	os.ReadFile(file)
	os.ReadDir(root)
	select {
	case <-changed:
		t.Fatal("read generated work")
	case <-time.After(40 * time.Millisecond):
	}
	if err := os.Mkdir(filepath.Join(root, thumbnailDirectory), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, thumbnailDirectory, "thumb.jpg"), []byte("private"), 0600); err != nil {
		t.Fatal(err)
	}
	select {
	case <-changed:
		t.Fatal("private cache generated work")
	case <-time.After(40 * time.Millisecond):
	}
	if err := os.Mkdir(filepath.Join(root, "nested"), 0700); err != nil {
		t.Fatal(err)
	}
	await(changed)
	changed = s.events().listen(workDiscover)
	if err := os.Rename(filepath.Join(root, "nested"), filepath.Join(root, "renamed")); err != nil {
		t.Fatal(err)
	}
	await(changed)
	changed = s.events().listen(workDiscover)
	if err := os.WriteFile(filepath.Join(root, "renamed", "new.txt"), []byte("changed"), 0600); err != nil {
		t.Fatal(err)
	}
	await(changed)
	job := s.events().listen(workCopy)
	if err := os.WriteFile(filepath.Join(state, workNotice), nil, 0600); err != nil {
		t.Fatal(err)
	}
	await(job)
}

func TestSavedWorkAndRetentionDeadlinesSurviveRestart(t *testing.T) {
	s := testNode(t, "disk")
	next := time.Now().Add(time.Hour).Truncate(time.Second)
	j := Job{ID: ID(), State: "waiting", Next: next.Unix()}
	if err := s.insert(j.ID, "copy", j.State, "", j); err != nil {
		t.Fatal(err)
	}
	restarted := &Service{db: s.db, config: s.config, vaults: s.vaults}
	if got := restarted.jobDeadline("copy"); !got.Equal(next) {
		t.Fatal("lost persisted retry", got, next)
	}
	edited := map[string]any{"state": "editing", "next": next.Unix()}
	if err := s.insert(ID(), mediaEditKind, "editing", "", edited); err != nil {
		t.Fatal(err)
	}
	if got := restarted.jobDeadline(mediaEditKind); !got.Equal(next) {
		t.Fatal("lost media-edit retry", got)
	}
	trash := Trash{ID: ID(), State: "retained", Expires: next.Unix()}
	if err := s.insert(trash.ID, "trash", trash.State, "", trash); err != nil {
		t.Fatal(err)
	}
	if got := restarted.maintenanceDeadline(); !got.Equal(next) {
		t.Fatal("lost retention deadline", got)
	}
	archive := archiveTask{ID: ID(), Kind: "ingest", State: "waiting", Next: next.Unix()}
	if err := s.insert(archive.ID, archiveTaskKind, archive.State, "", archive); err != nil {
		t.Fatal(err)
	}
	if got := restarted.archiveDeadline(true); !got.Equal(next) {
		t.Fatal("lost archive quiet/retry deadline", got)
	}
	// Derivative maintenance instances share the same wake channels.
	changed := s.events().listen(workEdit)
	s.archiveWriter().recordsChanged(mediaEditKind)
	select {
	case <-changed:
	default:
		t.Fatal("maintenance writer used a disconnected notifier")
	}
}

func TestDatabasePoolReusesConcurrentWorkerConnections(t *testing.T) {
	c := &quietConnector{}
	db := sql.OpenDB(c)
	configureDatabasePool(db)
	defer db.Close()
	ctx := t.Context()
	lease, err := db.Conn(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer lease.Close()
	for range 2 {
		var burst []*sql.Conn
		for range 4 {
			conn, err := db.Conn(ctx)
			if err != nil {
				t.Fatal(err)
			}
			burst = append(burst, conn)
		}
		for _, conn := range burst {
			conn.Close()
		}
	}
	if c.opens.Load() != 5 {
		t.Fatal("warm worker pool repeatedly opens connections", c.opens.Load())
	}
	if stats := db.Stats(); stats.MaxOpenConnections != 5 || stats.Idle != 4 {
		t.Fatal("pool ceiling or reuse budget changed", stats)
	}
}

// A follower API must wake the elected worker through the private marker, even
// though its in-memory notifier is independent. Startup must drain saved jobs.
func TestWorkerStartupAndFollowerSubmission(t *testing.T) {
	s := testNode(t, "disk")
	s.config.Rclone = testRcloneBinary(t)
	root := s.config.Roots[0].Path
	if err := os.WriteFile(filepath.Join(root, "source.txt"), []byte("event copy"), 0600); err != nil {
		t.Fatal(err)
	}
	follower := &Service{db: s.db, config: s.config, vaults: s.vaults}
	follower.events().running.Store(true)
	submit := func(destination string) Job {
		t.Helper()
		if err := os.Mkdir(filepath.Join(root, destination), 0700); err != nil {
			t.Fatal(err)
		}
		job := Job{ID: ID(), State: "queued", Request: CopyRequest{Operation: "copy", Items: []Item{{Source: "disk", Path: "source.txt"}}, Destination: Item{Source: "disk", Path: destination}}}
		if err := follower.insert(job.ID, "copy", job.State, "", job); err != nil {
			t.Fatal(err)
		}
		return job
	}
	await := func(job Job) {
		t.Helper()
		until := time.Now().Add(5 * time.Second)
		for time.Now().Before(until) {
			var current Job
			if err := s.read(job.ID, "copy", &current); err != nil {
				t.Fatal(err)
			}
			if current.State == "completed" {
				return
			}
			if current.State == "failed" {
				t.Fatalf("copy failed: %+v", current)
			}
			time.Sleep(10 * time.Millisecond)
		}
		t.Fatal("committed job did not wake worker")
	}
	saved := submit("startup")
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() { defer close(done); s.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		select {
		case <-done:
		case <-time.After(5 * time.Second):
			t.Error("workers did not stop")
		}
	})
	await(saved)
	// Wait for all startup passes to settle before submitting through the follower.
	time.Sleep(100 * time.Millisecond)
	await(submit("after-idle"))
	for _, name := range []string{"startup", "after-idle"} {
		data, err := os.ReadFile(filepath.Join(root, name, "source.txt"))
		if err != nil || string(data) != "event copy" {
			t.Fatal("copy mismatch", name, err)
		}
	}
}
