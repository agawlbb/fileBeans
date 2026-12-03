package service

// Media edits have their own journal: ordinary archive uploads remain read-only.
// Preparing both outputs precedes publication; publication retries are hash checked.
import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"golang.org/x/sys/unix"
)

const mediaEditKind = "mediaEdit"

type MediaEditRequest struct {
	Source   string       `json:"source"`
	Path     string       `json:"path"`
	Revision string       `json:"revision"`
	Turns    int          `json:"turns"`
	Crop     *DatasetCrop `json:"crop,omitempty"`
	Start    float64      `json:"start"`
	End      float64      `json:"end"`
}
type mediaEditInfo struct {
	Editable bool             `json:"editable"`
	Original *ArchiveEndpoint `json:"original,omitempty"`
	Revision string           `json:"revision,omitempty"`
	Image    bool             `json:"image"`
	Width    int              `json:"width"`
	Height   int              `json:"height"`
	Duration float64          `json:"duration"`
}
type mediaEditJob struct {
	ID              string           `json:"id"`
	State           string           `json:"state"`
	Error           string           `json:"error,omitempty"`
	Request         MediaEditRequest `json:"request"`
	Work            Item             `json:"work"`
	Link            *ArchiveLink     `json:"link,omitempty"`
	Result          Item             `json:"result"`
	Encoded         Item             `json:"encoded"`
	PreviousEncoded string           `json:"previousEncoded,omitempty"`
	EncodedRevision string           `json:"encodedRevision,omitempty"`
	Hash            string           `json:"hash,omitempty"`
	EncodedHash     string           `json:"encodedHash,omitempty"`
	TrashID         string           `json:"trashID,omitempty"`
	Next            int64            `json:"next,omitempty"`
}

func validateMediaEdit(req MediaEditRequest) error {
	p, e := filesystemPath(req.Path)
	if e != nil || p == "." || protected(p) || req.Source == "" || req.Source == "drive" || req.Source == "upload" || len(req.Revision) != 64 || req.Turns < 0 || req.Turns > 3 || !datasetCropValid(req.Crop) {
		return ErrUnsafe
	}
	for _, n := range []float64{req.Start, req.End} {
		if math.IsNaN(n) || math.IsInf(n, 0) || n < 0 {
			return ErrUnsafe
		}
	}
	return nil
}
func uneditedName(path string) string {
	ext := filepath.Ext(path)
	return strings.TrimSuffix(path, ext) + " unedited" + ext
}

// Keep ordinary moves/uploads/deletes from orphaning a queued edit or its
// recovery stage. Trusted edit publication uses separate revision checks.
func (s *Service) guardMediaEditWrite(source, path string, recursive bool) error {
	if s.db == nil || s.archiveTrusted {
		return nil
	}
	data, e := s.records(mediaEditKind)
	if e != nil {
		return e
	}
	p, _ := clean(path)
	for _, b := range data {
		var j mediaEditJob
		if json.Unmarshal(b, &j) != nil || j.State == "completed" || j.State == "failed" {
			continue
		}
		items := []Item{{Source: j.Request.Source, Path: j.Request.Path}}
		if j.Link != nil {
			rel, ok := archiveRelative(j.Link.Archive.Path, j.Request.Path)
			if ok {
				items = append(items, Item{Source: j.Link.Library.Source, Path: filepath.Join(j.Link.Library.Path, rel)})
			}
		}
		for _, item := range items {
			if source != item.Source {
				continue
			}
			target, _ := clean(item.Path)
			if archiveTouches(p, target, false) || recursive && within(target, p) {
				return ErrVaultBusy
			}
		}
	}
	return nil
}
func (s *Service) mediaEditLink(source, path string) (*ArchiveLink, bool, error) {
	links, e := s.archivePolicyLinks()
	if e != nil {
		return nil, false, e
	}
	for _, link := range links {
		if link.Library.Source == source {
			if _, ok := archiveRelative(link.Library.Path, path); ok {
				return &link, true, nil
			}
		}
		if link.Archive.Source == source {
			if _, ok := archiveRelative(link.Archive.Path, path); ok {
				return &link, false, nil
			}
		}
	}
	// Fail closed for filesystem aliases that were not resolved lexically.
	if s.peerFor(source) == nil {
		r, e := s.archiveWriter().root(source)
		if e != nil {
			return nil, false, e
		}
		defer r.Close()
		for _, link := range links {
			if e := archiveAliasPolicy(r, []ArchiveLink{{Archive: link.Library, Library: link.Archive}}, source, path, false); errors.Is(e, ErrArchiveReadOnly) {
				return &link, true, nil
			}
		}
		if e = archiveAliasPolicy(r, links, source, path, false); e != nil {
			return nil, false, e
		}
	}
	return nil, false, nil
}

// A mirrored archive submits to its existing coordinator. No client relays media.
func (s *Service) proxyMediaEdit(w http.ResponseWriter, r *http.Request, source string) bool {
	if s.config.Profile != "pi" || s.config.ArchiveCoordinator == "" || r.Header.Get("X-FileBeans-Peer") != "" {
		return false
	}
	for _, p := range s.config.Peers {
		if p.ID != s.config.ArchiveCoordinator {
			continue
		}
		if strings.HasPrefix(r.URL.Path, "/v1/media-edits/jobs/") {
			s.proxyPeer(p, w, r)
			return true
		}
		link, encoded, e := s.mediaEditLink(source, r.URL.Query().Get("path"))
		if e != nil {
			fail(w, e)
			return true
		}
		if link == nil {
			return false
		}
		q := r.URL.Query()
		q.Set("link", link.ID)
		if encoded {
			q.Set("role", "library")
		} else {
			q.Set("role", "archive")
		}
		r.URL.RawQuery = q.Encode()
		s.proxyPeer(p, w, r)
		return true
	}
	return false
}
func (s *Service) mediaEditForwardedSource(r *http.Request, source string) (string, error) {
	if r.Header.Get("X-FileBeans-Peer") == "" || r.URL.Query().Get("link") == "" {
		return source, nil
	}
	links, e := s.archivePolicyLinks()
	if e != nil {
		return "", e
	}
	for _, link := range links {
		if link.ID == r.URL.Query().Get("link") {
			endpoint := link.Archive
			if r.URL.Query().Get("role") == "library" {
				endpoint = link.Library
			}
			return endpoint.Source, nil
		}
	}
	return "", ErrUnsafe
}
func (s *Service) mediaEditRoutes(mux *http.ServeMux) {
	if !s.config.Filesystem.Enabled {
		return
	}
	mux.HandleFunc("GET /v1/media-edits/info", func(w http.ResponseWriter, r *http.Request) {
		source, path := r.URL.Query().Get("source"), r.URL.Query().Get("path")
		if s.proxyMediaEdit(w, r, source) {
			return
		}
		var routeError error
		source, routeError = s.mediaEditForwardedSource(r, source)
		if routeError != nil {
			fail(w, routeError)
			return
		}
		p, e := filesystemPath(path)
		if e != nil || protected(p) {
			fail(w, ErrUnsafe)
			return
		}
		link, encoded, e := s.mediaEditLink(source, p)
		if e != nil {
			fail(w, e)
			return
		}
		if encoded {
			root, err := s.archiveWriter().root(link.Archive.Source)
			if err != nil {
				fail(w, err)
				return
			}
			defer root.Close()
			rel, _ := archiveRelative(link.Library.Path, p)
			original, err := archiveMatch(root, link.Archive.Path, rel, false)
			if err != nil {
				fail(w, err)
				return
			}
			endpoint := s.publicArchiveLink(*link).Archive
			endpoint.Path = "/" + original
			reply(w, 200, mediaEditInfo{Original: &endpoint})
			return
		}
		root, e := s.archiveWriter().root(source)
		if e != nil {
			fail(w, e)
			return
		}
		defer root.Close()
		st, e := root.Stat(p)
		if e != nil {
			fail(w, e)
			return
		}
		// Probe remote originals via a bounded local stage, shared with edit jobs.
		work := Item{Source: source, Path: filepath.Dir(p)}
		if link != nil {
			work = Item{Source: link.Library.Source, Path: link.Library.Path}
		}
		work.Path, _ = clean(work.Path)
		wr, e := s.archiveWriter().root(work.Source)
		if e != nil {
			fail(w, e)
			return
		}
		defer wr.Close()
		stage := filepath.Join(work.Path, ".filebeans-stage/media-edits", "probe-"+ID())
		if e = mkdir(wr, stage); e != nil {
			fail(w, e)
			return
		}
		defer wr.RemoveAll(stage)
		input, e := s.mediaEditInput(r.Context(), root, p, wr, stage, filesystemRevision(st))
		if e != nil {
			fail(w, e)
			return
		}
		defer input.Close()
		plan, e := s.probeEditableMedia(r.Context(), input, p)
		if e != nil {
			reply(w, 415, map[string]string{"error": "Editing unavailable for this media"})
			return
		}
		width, height := plan.Video.Width, plan.Video.Height
		for _, d := range plan.Video.SideData {
			if d.Rotation%180 != 0 {
				width, height = height, width
			}
		}
		reply(w, 200, mediaEditInfo{Editable: true, Revision: filesystemRevision(st), Image: plan.Image, Width: width, Height: height, Duration: plan.Duration})
	})
	mux.HandleFunc("POST /v1/media-edits/jobs", func(w http.ResponseWriter, r *http.Request) {
		var req MediaEditRequest
		if body(r, &req) != nil || validateMediaEdit(req) != nil || key(r) == "" {
			fail(w, ErrUnsafe)
			return
		}
		req.Path, _ = filesystemPath(req.Path)
		// Preserve the body for explicit coordinator forwarding.
		data, _ := json.Marshal(req)
		r.Body = io.NopCloser(strings.NewReader(string(data)))
		r.ContentLength = int64(len(data))
		q := r.URL.Query()
		q.Set("source", req.Source)
		q.Set("path", req.Path)
		r.URL.RawQuery = q.Encode()
		if s.proxyMediaEdit(w, r, req.Source) {
			return
		}
		var routeError error
		req.Source, routeError = s.mediaEditForwardedSource(r, req.Source)
		if routeError != nil {
			fail(w, routeError)
			return
		}
		s.mu.Lock()
		defer s.mu.Unlock()
		var old mediaEditJob
		if e := s.existing(key(r), mediaEditKind, &old); e == nil {
			a, _ := json.Marshal(old.Request)
			b, _ := json.Marshal(req)
			if string(a) != string(b) {
				fail(w, ErrConflict)
				return
			}
			reply(w, 200, old)
			return
		}
		link, encoded, e := s.mediaEditLink(req.Source, req.Path)
		if e != nil {
			fail(w, e)
			return
		}
		if encoded {
			reply(w, 403, map[string]string{"error": "Edit the original in the linked archive."})
			return
		}
		root, e := s.archiveWriter().root(req.Source)
		if e != nil {
			fail(w, e)
			return
		}
		defer root.Close()
		p, _ := filesystemPath(req.Path)
		if e = safe(root, p); e != nil {
			fail(w, e)
			return
		}
		st, e := root.Stat(p)
		if e != nil {
			fail(w, e)
			return
		}
		if !st.Mode().IsRegular() || filesystemRevision(st) != req.Revision {
			fail(w, ErrConflict)
			return
		}
		if st.Mode().Perm()&0222 == 0 {
			fail(w, ErrAuthorization)
			return
		}
		work := Item{Source: req.Source, Path: filepath.Dir(p)}
		if link != nil {
			work = Item{Source: link.Library.Source, Path: link.Library.Path}
		}
		work.Path, _ = clean(work.Path)
		if s.peerFor(work.Source) != nil {
			fail(w, ErrUnsafe)
			return
		}
		j := mediaEditJob{ID: ID(), State: "queued", Request: req, Work: work, Link: link}
		if e = s.insert(j.ID, mediaEditKind, j.State, key(r), j); e != nil {
			fail(w, e)
			return
		}
		reply(w, 202, j)
	})
	mux.HandleFunc("GET /v1/media-edits/jobs/{id}", func(w http.ResponseWriter, r *http.Request) {
		// A Pi's linked edits are owned by its coordinator; local jobs win.
		var j mediaEditJob
		if e := s.read(r.PathValue("id"), mediaEditKind, &j); e != nil {
			if s.proxyMediaEdit(w, r, "") {
				return
			}
			fail(w, e)
			return
		}
		reply(w, 200, j)
	})
}

func editableMediaPlan(info mediaInfo, name string) (mediaPlan, error) {
	p, e := makeMediaPlan(info, name)
	if e != nil {
		return p, e
	}
	if p.Image {
		frames, _ := strconv.Atoi(p.Video.Frames)
		read, _ := strconv.Atoi(p.Video.ReadFrames)
		if frames > 1 || read > 1 || info.Format.Name == "gif" || info.Format.Name == "apng" {
			return p, ErrUnsupported
		}
	}
	if !p.Image && p.Duration < 0.1 {
		return p, ErrUnsupported
	}
	return p, nil
}

func (s *Service) probeEditableMedia(ctx context.Context, input *os.File, name string) (mediaPlan, error) {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Minute)
	defer cancel()
	probe := s
	if s.config.ArchiveMediaSocket == "" {
		probe = &Service{config: s.config, mediaWorker: true}
	}
	info, e := probe.probeArchiveMedia(ctx, input, false)
	if e != nil {
		return mediaPlan{}, e
	}
	plan, e := editableMediaPlan(info, name)
	if e != nil {
		return plan, e
	}
	if plan.Image {
		info, e = probe.probeArchiveMedia(ctx, input, true)
		if e != nil {
			return plan, e
		}
		return editableMediaPlan(info, name)
	}
	return plan, nil
}
func (s *Service) mediaEditInput(ctx context.Context, src rootFS, path string, work rootFS, stage, revision string) (*os.File, error) {
	if remote, ok := src.(*archivePeerRoot); ok {
		st, e := src.Stat(path)
		if e != nil {
			return nil, e
		}
		if filesystemRevision(st) != revision || st.Size() > archiveOutputLimit {
			return nil, ErrConflict
		}
		if _, e = archiveSpace(work, stage, st.Size()); e != nil {
			return nil, e
		}
		q := url.Values{"source": {peerSourceFor(remote.source, remote.peer.ID)}, "path": {path}}
		resp, e := peerRequest(ctx, remote.peer, "GET", "/v1/fs/content", q, nil)
		if e != nil {
			return nil, e
		}
		defer resp.Body.Close()
		if resp.StatusCode != 200 {
			return nil, peerError(resp.StatusCode)
		}
		out, e := work.OpenFile(filepath.Join(stage, "input"), os.O_RDWR|os.O_CREATE|os.O_EXCL, 0660)
		if e != nil {
			return nil, e
		}
		n, e := io.Copy(out, io.LimitReader(archiveReader{ctx, resp.Body}, st.Size()+1))
		latest, se := src.Stat(path)
		if e == nil && (n != st.Size() || se != nil || filesystemRevision(latest) != revision) {
			e = ErrConflict
		}
		if e == nil {
			e = out.Sync()
		}
		if e == nil {
			_, e = out.Seek(0, 0)
		}
		if e != nil {
			out.Close()
			return nil, e
		}
		return out, nil
	}
	if e := safe(src, path); e != nil {
		return nil, e
	}
	f, e := filesystemOpenFile(src, path)
	if e != nil {
		return nil, e
	}
	st, e := f.Stat()
	if e != nil || filesystemRevision(st) != revision {
		f.Close()
		return nil, ErrConflict
	}
	return f, nil
}

func (s *Service) mediaEditWorker(ctx context.Context) bool {
	data, e := s.records(mediaEditKind)
	if e != nil {
		return false
	}
	for _, b := range data {
		var j mediaEditJob
		if json.Unmarshal(b, &j) != nil || j.State == "completed" || j.State == "failed" || j.Next > time.Now().Unix() {
			continue
		}
		if j.State != "cleanup" {
			if e = s.archiveAdmission(ctx, j.State == "publishing"); e != nil {
				return false
			}
		}
		e = s.processMediaEdit(ctx, &j)
		if e != nil {
			j.Error = publicError(e)
			j.Next = time.Now().Add(time.Minute).Unix()
			if j.State != "publishing" && (errors.Is(e, ErrUnsafe) || errors.Is(e, ErrUnsupported) || errors.Is(e, ErrConflict)) {
				j.State = "failed"
				if wr, err := s.archiveWriter().root(j.Work.Source); err == nil {
					_ = wr.RemoveAll(mediaEditStage(j))
					wr.Close()
				}
			}
			_ = s.save(j.ID, mediaEditKind, j.State, &j)
		}
		return true
	}
	return false
}
func mediaEditStage(j mediaEditJob) string {
	return filepath.Join(j.Work.Path, ".filebeans-stage/media-edits", j.ID)
}
func (s *Service) processMediaEdit(ctx context.Context, j *mediaEditJob) error {
	writer := s.archiveWriter()
	src, e := writer.root(j.Request.Source)
	if e != nil {
		return e
	}
	defer src.Close()
	work, e := writer.root(j.Work.Source)
	if e != nil {
		return e
	}
	defer work.Close()
	base := mediaEditStage(*j)
	if j.State == "cleanup" {
		return s.finishMediaEdit(j, src, work)
	}
	if j.State == "queued" {
		// Check current routing again, including unlink/relink while queued.
		link, encoded, e := s.mediaEditLink(j.Request.Source, j.Request.Path)
		if e != nil {
			return e
		}
		if encoded || (link == nil) != (j.Link == nil) || link != nil && link.ID != j.Link.ID {
			return ErrConflict
		}
		if e = work.RemoveAll(base); e != nil {
			return e
		}
		if e = mkdir(work, base); e != nil {
			return e
		}
		input, e := s.mediaEditInput(ctx, src, j.Request.Path, work, base, j.Request.Revision)
		if e != nil {
			return e
		}
		defer input.Close()
		plan, e := s.probeEditableMedia(ctx, input, j.Request.Path)
		if e != nil {
			return e
		}
		if e = mediaEditPlan(&plan, j.Request); e != nil {
			return e
		}
		limit, e := archiveSpace(work, base, 0)
		if e != nil {
			return e
		}
		dir, e := work.Open(base)
		if e != nil {
			return e
		}
		e = s.encodeMediaEdit(ctx, input, dir, plan, j.Request, limit/3)
		dir.Close()
		if e != nil {
			return e
		}
		output := filepath.Join(base, "edited"+plan.Extension)
		if e = s.validateArchiveMedia(ctx, work, output, plan); e != nil {
			return e
		}
		j.Result = Item{Source: j.Request.Source, Path: strings.TrimSuffix(j.Request.Path, filepath.Ext(j.Request.Path)) + plan.Extension}
		j.Hash, e = archiveHashContext(ctx, work, output)
		if e != nil {
			return e
		}
		if j.Link != nil {
			rel, _ := archiveRelative(j.Link.Archive.Path, j.Request.Path)
			old, e := archiveMatch(work, j.Link.Library.Path, rel, false)
			if e != nil {
				return e
			}
			st, e := work.Stat(old)
			if e != nil {
				return e
			}
			j.PreviousEncoded = old
			j.EncodedRevision = filesystemRevision(st)
			f, e := filesystemOpenFile(work, output)
			if e != nil {
				return e
			}
			encoded, e := s.probeEditableMedia(ctx, f, output)
			if e != nil {
				f.Close()
				return e
			}
			if e = mkdir(work, filepath.Join(base, "encoded")); e != nil {
				f.Close()
				return e
			}
			dir, e := work.Open(filepath.Join(base, "encoded"))
			if e != nil {
				f.Close()
				return e
			}
			e = s.encodeArchiveMedia(ctx, f, dir, encoded, limit/3)
			f.Close()
			dir.Close()
			if e != nil {
				return e
			}
			enc := filepath.Join(base, "encoded", "output"+encoded.Extension)
			if e = s.validateArchiveMedia(ctx, work, enc, encoded); e != nil {
				return e
			}
			j.Encoded = Item{Source: j.Link.Library.Source, Path: strings.TrimSuffix(old, filepath.Ext(old)) + encoded.Extension}
			j.EncodedHash, e = archiveHashContext(ctx, work, enc)
			if e != nil {
				return e
			}
		}
		j.State = "publishing"
		j.Error = ""
		if e = s.save(j.ID, mediaEditKind, j.State, j); e != nil {
			return e
		}
	}
	// The durable publishing record owns every remaining recovery artifact.
	archiveMu.Lock()
	defer archiveMu.Unlock()
	s.fsMu.Lock()
	defer s.fsMu.Unlock()
	link, encoded, e := s.mediaEditLink(j.Request.Source, j.Request.Path)
	if e != nil {
		return e
	}
	if encoded || (link == nil) != (j.Link == nil) || link != nil && link.ID != j.Link.ID {
		return ErrConflict
	}
	if j.Link != nil {
		// Do not change either published file when the derivative has changed.
		if h, err := archiveHash(work, j.Encoded.Path); err != nil || h != j.EncodedHash {
			st, err := work.Stat(j.PreviousEncoded)
			if err != nil {
				return err
			}
			if filesystemRevision(st) != j.EncodedRevision {
				return ErrConflict
			}
		}
	}
	output := filepath.Join(base, "edited"+filepath.Ext(j.Result.Path))
	if j.TrashID == "" {
		var t Trash
		if remote, ok := src.(*archivePeerRoot); ok {
			e = remote.callContext(ctx, archivePeerRequest{Operation: "edit-backup", Path: j.Request.Path, Key: j.ID, Hash: j.Request.Revision}, &t)
		} else {
			t, e = writer.retainUnedited(ctx, j.Request.Source, j.Request.Path, j.Request.Revision, j.ID)
		}
		if e != nil {
			return e
		}
		j.TrashID = t.ID
		if e = s.save(j.ID, mediaEditKind, j.State, j); e != nil {
			return e
		}
	}
	// Stage a verified output on the original's owner before conditional publication.
	stage := filepath.Join(filepath.Dir(j.Request.Path), ".filebeans-stage/media-edits", j.ID, "replacement"+filepath.Ext(j.Result.Path))
	if e = writer.copyArchiveOriginal(ctx, work, output, src, stage, j.Hash, stage+".copy"); e != nil {
		return e
	}
	if remote, ok := src.(*archivePeerRoot); ok {
		e = remote.callContext(ctx, archivePeerRequest{Operation: "edit-publish", Path: j.Request.Path, Other: j.Result.Path, Stage: stage, Key: j.Request.Revision, Hash: j.Hash}, nil)
	} else {
		e = publishMediaEdit(src, j.Request.Path, j.Result.Path, stage, j.Request.Revision, j.Hash)
	}
	if e != nil {
		return e
	}
	if j.Link != nil {
		enc := filepath.Join(base, "encoded", "output"+filepath.Ext(j.Encoded.Path))
		if e = publishMediaEdit(work, j.PreviousEncoded, j.Encoded.Path, enc, j.EncodedRevision, j.EncodedHash); e != nil {
			return e
		}
		task := archiveTask{Library: j.Link.Library, Target: archiveTarget{Base: j.Link.Archive.Path}}
		if e = s.archiveThumbnail(ctx, &task, work, src, j.Encoded.Path, j.Result.Path); e != nil {
			return e
		}
	}
	if remote, ok := src.(*archivePeerRoot); ok {
		e = remote.callContext(ctx, archivePeerRequest{Operation: "edit-backup-complete", Key: j.TrashID}, nil)
	} else {
		e = writer.completeEditBackup(j.TrashID)
	}
	if e != nil {
		return e
	}
	j.State = "cleanup"
	if e = s.save(j.ID, mediaEditKind, j.State, j); e != nil {
		return e
	}
	return s.finishMediaEdit(j, src, work)
}
func (s *Service) finishMediaEdit(j *mediaEditJob, src, work rootFS) error {
	stage := filepath.Join(filepath.Dir(j.Request.Path), ".filebeans-stage/media-edits", j.ID)
	if e := src.RemoveAll(stage); e != nil {
		return e
	}
	if e := work.RemoveAll(mediaEditStage(*j)); e != nil {
		return e
	}
	j.State = "completed"
	j.Error = ""
	j.Next = 0
	s.archiveEpoch.Add(1)
	return s.save(j.ID, mediaEditKind, j.State, j)
}

// Backups are ordinary independently restorable Trash entries, with no pairing
// action. Copying preserves the live file until its edited replacement is ready.
func (s *Service) retainUnedited(ctx context.Context, source, path, revision, id string) (Trash, error) {
	var t Trash
	key := "media-edit-" + id
	if e := s.existing(key, "trash", &t); e == nil && t.State == "retained" {
		return t, nil
	}
	r, e := s.root(source)
	if e != nil {
		return t, e
	}
	defer r.Close()
	st, e := r.Stat(path)
	if e != nil {
		return t, e
	}
	if filesystemRevision(st) != revision {
		return t, ErrConflict
	}
	if t.ID == "" {
		now := time.Now().Unix()
		t = Trash{ID: ID(), Source: source, Original: uneditedName(path), Name: filepath.Base(uneditedName(path)), Deleted: now, Expires: now + int64(trashRetention/time.Second), State: "edit-backup", EditBackup: true, EditPending: true}
		if v := s.vaults.pathVault(source, path); v != nil && v.Path != "" {
			t.Vault = v.ID
			t.Storage = filepath.Join("trash", t.ID)
		}
		if e = s.insert(t.ID, "trash", t.State, key, t); e != nil {
			return t, e
		}
	}
	a, e := s.accessTrash(t)
	if e != nil {
		return t, e
	}
	defer a.close()
	if e = mkdir(a.bin, trashDirectory(t)); e != nil {
		return t, e
	}
	if e = s.copyArchiveOriginal(ctx, r, path, a.bin, trashPath(t), "", filepath.Join(trashDirectory(t), ".copy")); e != nil {
		return t, e
	}
	latest, e := r.Stat(path)
	if e != nil {
		return t, e
	}
	if filesystemRevision(latest) != revision {
		return t, ErrConflict
	}
	t.State = "retained"
	e = s.save(t.ID, "trash", t.State, t)
	return t, e
}

func (s *Service) completeEditBackup(id string) error {
	var t Trash
	if e := s.read(id, "trash", &t); e != nil {
		return e
	}
	if !t.EditBackup || t.State != "retained" {
		return ErrConflict
	}
	if !t.EditPending {
		return nil
	}
	t.EditPending = false
	t.Deleted = time.Now().Unix()
	t.Expires = t.Deleted + int64(trashRetention/time.Second)
	return s.save(t.ID, "trash", t.State, &t)
}

func publishMediaEdit(root rootFS, old, target, stage, revision, hash string) error {
	if h, e := archiveHash(root, target); e == nil && h == hash {
		if old != target {
			if st, e := root.Stat(old); e == nil {
				if filesystemRevision(st) != revision {
					return ErrConflict
				}
				if e = root.Remove(old); e != nil {
					return e
				}
			}
		}
		return nil
	}
	st, e := root.Stat(old)
	if e != nil {
		return e
	}
	if filesystemRevision(st) != revision {
		return ErrConflict
	}
	if e = safe(root, target); e != nil {
		return e
	}
	if e = filenameConflict(root, target, old, false); e != nil {
		return e
	}
	if h, e := archiveHash(root, stage); e != nil || h != hash {
		return ErrConflict
	}
	// Renameat replaces only the revision-checked destination. Source and
	// destination descriptors remain pinned under the protection lease.
	a, e := root.Open(filepath.Dir(stage))
	if e != nil {
		return e
	}
	defer a.Close()
	b, e := root.Open(filepath.Dir(target))
	if e != nil {
		return e
	}
	defer b.Close()
	if e = unix.Renameat(int(a.Fd()), filepath.Base(stage), int(b.Fd()), filepath.Base(target)); e != nil {
		return e
	}
	if e = syncDir(root, filepath.Dir(target)); e != nil {
		return e
	}
	if target != old {
		if e = root.Remove(old); e != nil {
			return e
		}
	}
	return syncDir(root, filepath.Dir(old))
}

func mediaEditPlan(p *mediaPlan, req MediaEditRequest) error {
	p.Copy = false
	p.Edited = true
	if p.Image {
		if req.Start != 0 || req.End != 0 || req.Turns == 0 && req.Crop == nil {
			return ErrUnsafe
		}
		if strings.EqualFold(filepath.Ext(req.Path), ".png") {
			p.Extension = ".png"
		}
		if strings.EqualFold(filepath.Ext(req.Path), ".jpeg") && p.Extension == ".jpg" {
			p.Extension = ".jpeg"
		}
		for _, d := range p.Video.SideData {
			if d.Rotation%180 != 0 {
				p.Video.Width, p.Video.Height = p.Video.Height, p.Video.Width
			}
		}
		if req.Turns%2 != 0 {
			p.Video.Width, p.Video.Height = p.Video.Height, p.Video.Width
		}
		if c := req.Crop; c != nil {
			p.Video.Width = max(1, int(math.Round(float64(p.Video.Width)*c.Width)))
			p.Video.Height = max(1, int(math.Round(float64(p.Video.Height)*c.Height)))
		}
	} else {
		if req.Turns != 0 || req.Crop != nil || req.End <= req.Start || req.End > p.Duration+0.01 || req.End-req.Start < 0.1 || req.Start == 0 && math.Abs(req.End-p.Duration) < 0.001 {
			return ErrUnsafe
		}
		p.Duration = req.End - req.Start
	}
	return nil
}
func (s *Service) encodeMediaEdit(ctx context.Context, input, directory *os.File, p mediaPlan, edit MediaEditRequest, limit int64) error {
	if s.config.ArchiveMediaSocket != "" {
		_, e := s.mediaCall(ctx, mediaRequest{Operation: "edit", Plan: p, Edit: &edit, Limit: limit}, input, directory)
		return e
	}
	if _, e := input.Seek(0, 0); e != nil {
		return e
	}
	args := []string{"-hide_banner", "-nostdin", "-v", "error", "-threads", "1", "-filter_threads", "1"}
	args = append(args, mediaInputArgs()...)
	args = append(args, "-i", "/proc/self/fd/3")
	encoding := encodeArgs(p)
	if p.Image {
		filters := []string{}
		for i := 0; i+1 < len(encoding); i++ {
			if encoding[i] == "-vf" {
				filters = append(filters, encoding[i+1])
				encoding = append(encoding[:i], encoding[i+2:]...)
				break
			}
		}
		switch edit.Turns {
		case 1:
			filters = append(filters, "transpose=clock")
		case 2:
			filters = append(filters, "hflip", "vflip")
		case 3:
			filters = append(filters, "transpose=cclock")
		}
		if c := edit.Crop; c != nil {
			filters = append(filters, fmt.Sprintf("crop=w='max(1,round(iw*%.9f))':h='max(1,round(ih*%.9f))':x='round(iw*%.9f)':y='round(ih*%.9f)':exact=1", c.Width, c.Height, c.X, c.Y))
		}
		if len(filters) > 0 {
			encoding = append(encoding, "-vf", strings.Join(filters, ","))
		}
	} else {
		// Originals retain full resolution. The paired encode applies the
		// existing size/bitrate preset in a separate pass.
		for i := 0; i < len(encoding)-1; i++ {
			if encoding[i] == "-vf" {
				encoding[i+1] = strings.Split(encoding[i+1], ",scale=w='if")[0]
			}
		}
		encoding = append([]string{"-ss", fmt.Sprintf("%.9f", edit.Start), "-t", fmt.Sprintf("%.9f", edit.End-edit.Start)}, encoding...)
	}
	for i, arg := range encoding {
		if arg == "-threads" && i+1 < len(encoding) {
			encoding[i+1] = "1"
		}
		encoding[i] = strings.ReplaceAll(arg, "pools=4:frame-threads=2", "pools=none:frame-threads=1")
	}
	args = append(args, encoding...)
	args = append(args, "-map_metadata", "-1", "-fs", fmt.Sprint(limit), "/proc/self/fd/4/edited"+p.Extension)
	cmd := s.archiveMediaCommand(ctx, s.config.Normalization.defaults().FFmpeg, args...)
	cmd.ExtraFiles = []*os.File{input, directory}
	cmd.Dir = fmt.Sprintf("/proc/self/fd/%d", directory.Fd())
	cmd.Env = []string{"PATH=/usr/bin:/bin", "TMPDIR=/proc/self/fd/4", "HOME=/proc/self/fd/4"}
	cmd.Stdout = io.Discard
	var diagnostic limitedBuffer
	diagnostic.limit = 4096
	cmd.Stderr = &diagnostic
	if e := cmd.Run(); e != nil {
		return &archiveEncodingError{cause: e, diagnostic: string(diagnostic.data)}
	}
	return nil
}
