package service

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/png"
	"math"
	"net/http/httptest"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func editRequest(s *Service, method, path string, value any, key string) *httptest.ResponseRecorder {
	b, _ := json.Marshal(value)
	r := httptest.NewRequest(method, path, bytes.NewReader(b))
	r.Header.Set("Authorization", "Bearer "+s.config.Token)
	if key != "" {
		r.Header.Set("Idempotency-Key", key)
	}
	w := httptest.NewRecorder()
	s.Handler().ServeHTTP(w, r)
	return w
}
func editPhoto(t *testing.T, base, path string) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, 80, 40))
	for y := 0; y < 40; y++ {
		for x := 0; x < 80; x++ {
			img.Set(x, y, color.NRGBA{uint8(x * 3), uint8(y * 6), 20, 128})
		}
	}
	var b bytes.Buffer
	if e := png.Encode(&b, img); e != nil {
		t.Fatal(e)
	}
	if e := os.MkdirAll(filepath.Dir(filepath.Join(base, path)), 0770); e != nil {
		t.Fatal(e)
	}
	if e := os.WriteFile(filepath.Join(base, path), b.Bytes(), 0660); e != nil {
		t.Fatal(e)
	}
	return b.Bytes()
}
func editRevision(t *testing.T, s *Service, source, path string) string {
	t.Helper()
	root, e := s.archiveWriter().root(source)
	if e != nil {
		t.Fatal(e)
	}
	defer root.Close()
	p, _ := clean(path)
	st, e := root.Stat(p)
	if e != nil {
		t.Fatal(e)
	}
	return filesystemRevision(st)
}
func submitEdit(t *testing.T, s *Service, req MediaEditRequest) mediaEditJob {
	t.Helper()
	w := editRequest(s, "POST", "/v1/media-edits/jobs", req, ID())
	if w.Code != 202 {
		t.Fatal(w.Code, w.Body.String())
	}
	var j mediaEditJob
	if e := json.Unmarshal(w.Body.Bytes(), &j); e != nil {
		t.Fatal(e)
	}
	return j
}
func requireEditingTools(t *testing.T) {
	t.Helper()
	for _, tool := range []string{"/usr/bin/ffmpeg", "/usr/bin/ffprobe", "/usr/bin/prlimit"} {
		if _, e := os.Stat(tool); e != nil {
			t.Skip(tool, e)
		}
	}
}
func checkEditDimensions(t *testing.T, path string, w, h int) {
	t.Helper()
	f, e := os.Open(path)
	if e != nil {
		t.Fatal(e)
	}
	defer f.Close()
	config, _, e := image.DecodeConfig(f)
	if e != nil || config.Width != w || config.Height != h {
		t.Fatalf("dimensions %v: %v; want %dx%d", config, e, w, h)
	}
}
func TestMediaEditPhotoTrashRetentionRestoreAndRepeatedSaves(t *testing.T) {
	requireEditingTools(t)
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	original := editPhoto(t, base, "photo.png")
	req := MediaEditRequest{Source: "local", Path: "/photo.png", Revision: editRevision(t, s, "local", "photo.png"), Turns: 1, Crop: &DatasetCrop{X: .25, Y: .25, Width: .5, Height: .5}}
	j := submitEdit(t, s, req)
	if e := s.processMediaEdit(context.Background(), &j); e != nil {
		t.Fatal(e)
	}
	if j.State != "completed" {
		t.Fatal(j.State)
	}
	checkEditDimensions(t, filepath.Join(base, "photo.png"), 20, 40)
	var trash Trash
	if e := s.read(j.TrashID, "trash", &trash); e != nil {
		t.Fatal(e)
	}
	if !trash.EditBackup || trash.Name != "photo unedited.png" || trash.Original != "photo unedited.png" || trash.Expires-trash.Deleted != 10*24*3600 {
		t.Fatal(trash)
	}
	got, e := os.ReadFile(filepath.Join(base, trashPath(trash)))
	if e != nil || !bytes.Equal(got, original) {
		t.Fatal("backup differs", e)
	}
	if e = s.restore(trash.ID); e != nil {
		t.Fatal(e)
	}
	got, e = os.ReadFile(filepath.Join(base, "photo unedited.png"))
	if e != nil || !bytes.Equal(got, original) {
		t.Fatal("restore differs", e)
	}
	checkEditDimensions(t, filepath.Join(base, "photo.png"), 20, 40)
	// A second save retains the immediately preceding edit, independently.
	req.Revision = editRevision(t, s, "local", "photo.png")
	req.Turns = 2
	req.Crop = nil
	next := submitEdit(t, s, req)
	if e = s.processMediaEdit(context.Background(), &next); e != nil {
		t.Fatal(e)
	}
	if next.TrashID == j.TrashID {
		t.Fatal("reused backup")
	}
	if e = s.restore(next.TrashID); !errors.Is(e, ErrConflict) {
		t.Fatal("restore overwrote unedited sibling", e)
	}
	root, e := s.archiveWriter().root("local")
	if e != nil {
		t.Fatal(e)
	}
	defer root.Close()
	if _, e = root.Stat(mediaEditStage(next)); !errors.Is(e, os.ErrNotExist) {
		t.Fatal("scratch retained", e)
	}
	var second Trash
	s.read(next.TrashID, "trash", &second)
	second.Expires = time.Now().Unix() - 1
	s.save(second.ID, "trash", second.State, second)
	if e = s.purge(&second); e != nil {
		t.Fatal(e)
	}
}

func linkEditingFolders(t *testing.T, s *Service, library, archive ArchiveEndpoint) ArchiveLink {
	t.Helper()
	w := editRequest(s, "POST", "/v1/archive-links", map[string]any{
		"library": Item{Source: library.Source, Path: library.Path, ServerID: library.ServerID},
		"archive": Item{Source: archive.Source, Path: archive.Path, ServerID: archive.ServerID},
	}, ID())
	if w.Code != 201 {
		t.Fatal(w.Code, w.Body.String())
	}
	var link ArchiveLink
	json.Unmarshal(w.Body.Bytes(), &link)
	return link
}
func TestMediaEditLinkedPhotoRefreshAndEncodedRejection(t *testing.T) {
	requireEditingTools(t)
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	original := editPhoto(t, base, "archive/photo.png")
	editPhoto(t, base, "library/photo.png")
	linkEditingFolders(t, s, ArchiveEndpoint{Source: "local", Path: "/library"}, ArchiveEndpoint{Source: "local", Path: "/archive"})
	q := url.Values{"source": {"local"}, "path": {"/library/photo.png"}}
	w := editRequest(s, "GET", "/v1/media-edits/info?"+q.Encode(), nil, "")
	if w.Code != 200 {
		t.Fatal(w.Code, w.Body.String())
	}
	var info mediaEditInfo
	json.Unmarshal(w.Body.Bytes(), &info)
	if info.Editable || info.Original == nil || info.Original.Path != "/archive/photo.png" {
		t.Fatal(info)
	}
	req := MediaEditRequest{Source: "local", Path: "/library/photo.png", Revision: editRevision(t, s, "local", "library/photo.png"), Turns: 1}
	w = editRequest(s, "POST", "/v1/media-edits/jobs", req, ID())
	if w.Code != 403 {
		t.Fatal("encoded editable", w.Code, w.Body.String())
	}
	// Existing ordinary writes to archives must remain forbidden.
	root, e := s.root("local")
	if e != nil {
		t.Fatal(e)
	}
	if e = root.WriteFile("archive/photo.png", []byte("bad"), 0660); !errors.Is(e, ErrArchiveReadOnly) {
		t.Fatal(e)
	}
	root.Close()
	req.Path = "/archive/photo.png"
	req.Revision = editRevision(t, s, "local", req.Path)
	j := submitEdit(t, s, req)
	if e = s.processMediaEdit(context.Background(), &j); e != nil {
		t.Fatal(e)
	}
	checkEditDimensions(t, filepath.Join(base, "archive/photo.png"), 40, 80)
	checkEditDimensions(t, filepath.Join(base, "library/photo.png"), 40, 80)
	var trash Trash
	s.read(j.TrashID, "trash", &trash)
	got, e := os.ReadFile(filepath.Join(base, trashPath(trash)))
	if e != nil || !bytes.Equal(got, original) {
		t.Fatal("linked backup", e)
	}
	if e = s.restore(trash.ID); e != nil {
		t.Fatal("linked backup restore", e)
	}
	checkEditDimensions(t, filepath.Join(base, "library/photo.png"), 40, 80)
	tasks, e := s.archiveTasks()
	if e != nil || len(tasks) != 0 {
		t.Fatal("edit/restore queued linked deletion", tasks, e)
	}
}

func TestMediaEditIdempotencyAndRevisionConflicts(t *testing.T) {
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	editPhoto(t, base, "photo.png")
	req := MediaEditRequest{Source: "local", Path: "/photo.png", Revision: editRevision(t, s, "local", "photo.png"), Turns: 1}
	k := ID()
	first := editRequest(s, "POST", "/v1/media-edits/jobs", req, k)
	second := editRequest(s, "POST", "/v1/media-edits/jobs", req, k)
	var a, b mediaEditJob
	json.Unmarshal(first.Body.Bytes(), &a)
	json.Unmarshal(second.Body.Bytes(), &b)
	if first.Code != 202 || second.Code != 200 || a.ID != b.ID {
		t.Fatal(first.Code, second.Code, a, b)
	}
	req.Turns = 2
	if w := editRequest(s, "POST", "/v1/media-edits/jobs", req, k); w.Code != 409 {
		t.Fatal(w.Code)
	}
	os.WriteFile(filepath.Join(base, "photo.png"), []byte("changed"), 0660)
	if w := editRequest(s, "POST", "/v1/media-edits/jobs", req, ID()); w.Code != 409 {
		t.Fatal(w.Code)
	}
	if e := s.processMediaEdit(context.Background(), &a); !errors.Is(e, ErrConflict) {
		t.Fatal(e)
	}
	data, _ := s.records("trash")
	if len(data) != 0 {
		t.Fatal("conflict created backup")
	}
}

func TestMediaEditBackupFailurePreservesPublishedMedia(t *testing.T) {
	requireEditingTools(t)
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	original := editPhoto(t, base, "photo.png")
	// A non-directory Trash destination deterministically fails before replacement.
	os.WriteFile(filepath.Join(base, "Trash"), []byte("blocked"), 0660)
	j := submitEdit(t, s, MediaEditRequest{Source: "local", Path: "/photo.png", Revision: editRevision(t, s, "local", "photo.png"), Turns: 1})
	if e := s.processMediaEdit(context.Background(), &j); e == nil {
		t.Fatal("saved without backup")
	}
	got, _ := os.ReadFile(filepath.Join(base, "photo.png"))
	if !bytes.Equal(got, original) {
		t.Fatal("original changed")
	}
	os.Remove(filepath.Join(base, "Trash"))
	if e := s.processMediaEdit(context.Background(), &j); e != nil {
		t.Fatal("retry", e)
	}
	data, _ := s.records("trash")
	if len(data) != 1 {
		t.Fatal("duplicate backups", len(data))
	}
	// A restart during cleanup never needs already-removed encoder outputs.
	j.State = "cleanup"
	s.save(j.ID, mediaEditKind, j.State, &j)
	if e := s.processMediaEdit(context.Background(), &j); e != nil || j.State != "completed" {
		t.Fatal("cleanup recovery", e, j.State)
	}
}

func TestMediaEditValidation(t *testing.T) {
	base := MediaEditRequest{Source: "local", Path: "/photo.png", Revision: strings.Repeat("a", 64), Turns: 1}
	for _, modify := range []func(*MediaEditRequest){func(r *MediaEditRequest) { r.Turns = 4 }, func(r *MediaEditRequest) { r.Start = math.NaN() }, func(r *MediaEditRequest) { r.Crop = &DatasetCrop{X: .9, Y: 0, Width: .5, Height: 1} }, func(r *MediaEditRequest) { r.Path = "/../escape" }, func(r *MediaEditRequest) { r.Path = "/.filebeans-stage/file" }} {
		req := base
		modify(&req)
		if validateMediaEdit(req) == nil {
			t.Fatal(req)
		}
	}
	p := mediaPlan{Image: false, Duration: 5}
	if mediaEditPlan(&p, MediaEditRequest{Start: 4, End: 6}) == nil {
		t.Fatal("trim beyond end")
	}
	var info mediaInfo
	info.Format.Name = "gif"
	info.Streams = []mediaStreamInfo{{Type: "video", Width: 20, Height: 20, Frames: "2"}}
	if _, e := editableMediaPlan(info, "animated.gif"); !errors.Is(e, ErrUnsupported) {
		t.Fatal(e)
	}
}

func TestMediaEditPeerOriginalRoutingAndBackup(t *testing.T) {
	requireEditingTools(t)
	library, archive, _ := archivePeers(t)
	editPhoto(t, library.config.Roots[0].Path, "library/photo.png")
	original := editPhoto(t, archive.config.Roots[0].Path, "originals/photo.png")
	linkEditingFolders(t, library, ArchiveEndpoint{Source: "VPS", Path: "/library"}, ArchiveEndpoint{Source: "Samba", ServerID: "pi", Path: "/originals"})
	req := MediaEditRequest{Source: "Samba", Path: "/originals/photo.png", Revision: editRevision(t, archive, "Samba", "originals/photo.png"), Turns: 3}
	j := submitEdit(t, archive, req)
	if j.Request.Source != "peer:pi:Samba" {
		t.Fatal("not coordinated", j.Request.Source)
	}
	if e := library.processMediaEdit(context.Background(), &j); e != nil {
		t.Fatal(e)
	}
	checkEditDimensions(t, filepath.Join(library.config.Roots[0].Path, "library/photo.png"), 40, 80)
	checkEditDimensions(t, filepath.Join(archive.config.Roots[0].Path, "originals/photo.png"), 40, 80)
	var trash Trash
	if e := archive.read(j.TrashID, "trash", &trash); e != nil {
		t.Fatal(e)
	}
	got, e := os.ReadFile(filepath.Join(archive.config.Roots[0].Path, trashPath(trash)))
	if e != nil || !bytes.Equal(got, original) {
		t.Fatal(e)
	}
	w := editRequest(archive, "GET", "/v1/media-edits/jobs/"+j.ID, nil, "")
	if w.Code != 200 {
		t.Fatal(w.Code, w.Body.String())
	}
	if e = archive.restore(trash.ID); e != nil {
		t.Fatal(e)
	}
}

func TestMediaEditVideoTrim(t *testing.T) {
	requireEditingTools(t)
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	input := filepath.Join(base, "clip.mp4")
	cmd := exec.Command("/usr/bin/ffmpeg", "-v", "error", "-threads", "1", "-filter_threads", "1", "-f", "lavfi", "-i", "testsrc2=size=160x120:rate=10:duration=2", "-f", "lavfi", "-i", "sine=frequency=440:duration=2", "-c:v", "libx264", "-threads", "1", "-c:a", "aac", "-fs", "1048576", input)
	if out, e := cmd.CombinedOutput(); e != nil {
		t.Fatal(e, string(out))
	}
	j := submitEdit(t, s, MediaEditRequest{Source: "local", Path: "/clip.mp4", Revision: editRevision(t, s, "local", "clip.mp4"), Start: .4, End: 1.4})
	if e := s.processMediaEdit(context.Background(), &j); e != nil {
		t.Fatal(e)
	}
	f, e := os.Open(input)
	if e != nil {
		t.Fatal(e)
	}
	defer f.Close()
	info, e := s.probeMedia(context.Background(), f, false)
	if e != nil {
		t.Fatal(e)
	}
	p, e := makeMediaPlan(info, "clip.mp4")
	if e != nil || math.Abs(p.Duration-1) > .2 || p.Audio == nil {
		t.Fatal(p, e)
	}
}

func TestMediaEditWorkerSocketAndOddCrop(t *testing.T) {
	requireEditingTools(t)
	s := testNode(t, "local")
	proxy := testMediaWorker(t, healthyMediaWorker())
	s.config.ArchiveMediaSocket = proxy.config.ArchiveMediaSocket
	base := s.config.Roots[0].Path
	editPhoto(t, base, "photo.png")
	j := submitEdit(t, s, MediaEditRequest{Source: "local", Path: "/photo.png", Revision: editRevision(t, s, "local", "photo.png"), Crop: &DatasetCrop{X: 0, Y: 0, Width: 0.5125, Height: 0.525}})
	if e := s.processMediaEdit(context.Background(), &j); e != nil {
		t.Fatal(e)
	}
	checkEditDimensions(t, filepath.Join(base, "photo.png"), 41, 21)
}

func TestMediaEditPendingBackupCannotRestoreOrExpire(t *testing.T) {
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	editPhoto(t, base, "photo.png")
	writer := s.archiveWriter()
	revision := editRevision(t, s, "local", "photo.png")
	t1, e := writer.retainUnedited(context.Background(), "local", "photo.png", revision, ID())
	if e != nil {
		t.Fatal(e)
	}
	if e = s.restore(t1.ID); !errors.Is(e, ErrConflict) {
		t.Fatal("restored recovery bytes", e)
	}
	if e = s.purge(&t1); !errors.Is(e, ErrConflict) {
		t.Fatal("purged recovery bytes", e)
	}
	if e = writer.completeEditBackup(t1.ID); e != nil {
		t.Fatal(e)
	}
	if e = s.restore(t1.ID); e != nil {
		t.Fatal(e)
	}
}

func TestMediaEditQueuedFilesAndParentsCannotMove(t *testing.T) {
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	editPhoto(t, base, "photos/photo.png")
	j := submitEdit(t, s, MediaEditRequest{Source: "local", Path: "photos/photo.png", Revision: editRevision(t, s, "local", "photos/photo.png"), Turns: 1})
	for _, path := range []string{"photos/photo.png", "photos"} {
		if e := s.guardArchiveWrite("local", path, true); !errors.Is(e, ErrVaultBusy) {
			t.Fatal(path, e)
		}
	}
	if e := s.guardArchiveWrite("local", "other.png", false); e != nil {
		t.Fatal("unrelated blocked", e)
	}
	j.State = "completed"
	s.save(j.ID, mediaEditKind, j.State, j)
	if e := s.guardArchiveWrite("local", "photos", true); e != nil {
		t.Fatal("completed blocks move", e)
	}
}

func TestMediaEditProtectedJournal(t *testing.T) {
	s := testVaultService()
	j := mediaEditJob{ID: ID(), Request: MediaEditRequest{Source: "Protected", Path: "private/photo.png"}, Work: Item{Source: "Other", Path: "private/stage"}}
	plain, _ := json.Marshal(j)
	sealed, e := s.encodeRecord(j.ID, mediaEditKind, plain)
	if e != nil {
		t.Fatal(e)
	}
	if bytes.Contains(sealed, []byte("photo.png")) || bytes.Contains(sealed, []byte("private/stage")) {
		t.Fatal("plaintext edit journal")
	}
	s.vaults.states[0].unlocked = false
	if _, e = s.decodeRecord(j.ID, mediaEditKind, sealed); !errors.Is(e, ErrVaultLocked) {
		t.Fatal("locked journal readable", e)
	}
}

func TestMediaEditLockedOriginalRejected(t *testing.T) {
	s := testNode(t, "Protected")
	editPhoto(t, s.config.Roots[0].Path, "photo.png")
	st, _ := os.Stat(filepath.Join(s.config.Roots[0].Path, "photo.png"))
	s.vaults = testVaultService().vaults
	s.vaults.states[0].unlocked = false
	req := MediaEditRequest{Source: "Protected", Path: "photo.png", Revision: filesystemRevision(st), Turns: 1}
	if w := editRequest(s, "POST", "/v1/media-edits/jobs", req, ID()); w.Code != 409 {
		t.Fatal(w.Code, w.Body.String())
	}
}

func TestMediaEditRecoversAfterOriginalPublication(t *testing.T) {
	requireEditingTools(t)
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	editPhoto(t, base, "archive/photo.png")
	editPhoto(t, base, "library/photo.png")
	linkEditingFolders(t, s, ArchiveEndpoint{Source: "local", Path: "/library"}, ArchiveEndpoint{Source: "local", Path: "/archive"})
	j := submitEdit(t, s, MediaEditRequest{Source: "local", Path: "archive/photo.png", Revision: editRevision(t, s, "local", "archive/photo.png"), Turns: 1})
	os.WriteFile(filepath.Join(base, "Trash"), []byte("blocked"), 0660)
	if e := s.processMediaEdit(context.Background(), &j); e == nil || j.State != "publishing" {
		t.Fatal(e, j.State)
	}
	os.Remove(filepath.Join(base, "Trash"))
	writer := s.archiveWriter()
	backup, e := writer.retainUnedited(context.Background(), j.Request.Source, j.Request.Path, j.Request.Revision, j.ID)
	if e != nil {
		t.Fatal(e)
	}
	j.TrashID = backup.ID
	if e = s.save(j.ID, mediaEditKind, j.State, j); e != nil {
		t.Fatal(e)
	}
	root, e := writer.root("local")
	if e != nil {
		t.Fatal(e)
	}
	defer root.Close()
	// Publish only the original, then resume from the persisted publishing record.
	if e = publishMediaEdit(root, j.Request.Path, j.Result.Path, filepath.Join(mediaEditStage(j), "edited.png"), j.Request.Revision, j.Hash); e != nil {
		t.Fatal(e)
	}
	checkEditDimensions(t, filepath.Join(base, "archive/photo.png"), 40, 80)
	checkEditDimensions(t, filepath.Join(base, "library/photo.png"), 80, 40)
	// The real path copies the output before publication. Recreate that retained
	// encoder output from the already verified original for this crash fixture.
	if e = writer.copyArchiveOriginal(context.Background(), root, j.Result.Path, root, filepath.Join(mediaEditStage(j), "edited.png"), j.Hash, filepath.Join(mediaEditStage(j), "fixture-copy")); e != nil {
		t.Fatal(e)
	}
	var recovered mediaEditJob
	if e = s.read(j.ID, mediaEditKind, &recovered); e != nil {
		t.Fatal(e)
	}
	if e = s.processMediaEdit(context.Background(), &recovered); e != nil {
		t.Fatal(e)
	}
	checkEditDimensions(t, filepath.Join(base, "library/photo.png"), 40, 80)
	data, _ := s.records("trash")
	if len(data) != 1 {
		t.Fatal("duplicate backup", len(data))
	}
}

func TestMediaEditAliasAndReadOnlyPermissionRejection(t *testing.T) {
	s := testNode(t, "local")
	base := s.config.Roots[0].Path
	editPhoto(t, base, "archive/photo.png")
	editPhoto(t, base, "library/photo.png")
	linkEditingFolders(t, s, ArchiveEndpoint{Source: "local", Path: "/library"}, ArchiveEndpoint{Source: "local", Path: "/archive"})
	if e := os.Symlink("library", filepath.Join(base, "alias")); e != nil {
		t.Fatal(e)
	}
	req := MediaEditRequest{Source: "local", Path: "alias/photo.png", Revision: editRevision(t, s, "local", "library/photo.png"), Turns: 1}
	if w := editRequest(s, "POST", "/v1/media-edits/jobs", req, ID()); w.Code < 400 {
		t.Fatal("alias editable", w.Code)
	}
	editPhoto(t, base, "readonly.png")
	os.Chmod(filepath.Join(base, "readonly.png"), 0440)
	req.Path = "readonly.png"
	req.Revision = editRevision(t, s, "local", req.Path)
	if w := editRequest(s, "POST", "/v1/media-edits/jobs", req, ID()); w.Code != 403 {
		t.Fatal("read only editable", w.Code)
	}
}
