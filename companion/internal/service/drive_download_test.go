package service

import (
	"bytes"
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestDriveDownloadStreamsAndResumes(t *testing.T) {
	data := bytes.Repeat([]byte("streamed Google bytes"), 100000)
	for _, mode := range []string{"fresh", "resume", "complete", "empty", "corrupt-prefix", "truncated", "changed-before", "changed-after"} {
		t.Run(mode, func(t *testing.T) {
			s := testNode(t, "VPS")
			fixtureGrant(t, s, true)
			payload := data
			if mode == "empty" {
				payload = nil
			}
			f := File{Source: "drive", From: "stream-fixture", To: "file", Version: "1", Size: int64(len(payload)), Hash: fmt.Sprintf("sha256:%x", sha256.Sum256(payload))}
			file, err := os.OpenFile(filepath.Join(t.TempDir(), "staged"), os.O_CREATE|os.O_RDWR, 0600)
			if err != nil {
				t.Fatal(err)
			}
			defer file.Close()
			offset := 0
			if mode == "resume" || mode == "corrupt-prefix" {
				offset = 300001
			}
			if mode == "complete" {
				offset = len(payload)
			}
			prefix := bytes.Clone(payload[:offset])
			if mode == "corrupt-prefix" {
				prefix[0] ^= 1
			}
			if _, err = file.Write(prefix); err != nil {
				t.Fatal(err)
			}
			var metadata, downloads int
			previous := googleHTTP
			t.Cleanup(func() { googleHTTP = previous })
			googleHTTP = &http.Client{Transport: roundTrip(func(r *http.Request) (*http.Response, error) {
				if r.URL.Query().Get("alt") != "media" {
					metadata++
					version := "1"
					if mode == "changed-before" || mode == "changed-after" && metadata > 1 {
						version = "2"
					}
					return jsonResponse(200, DriveItem{ID: f.From, Version: version}), nil
				}
				downloads++
				wantRange := ""
				if offset > 0 {
					wantRange = fmt.Sprintf("bytes=%d-", offset)
				}
				if r.Header.Get("Range") != wantRange {
					t.Errorf("resume range %q, want %q", r.Header.Get("Range"), wantRange)
				}
				body := payload[offset:]
				if mode == "truncated" && downloads == 1 {
					body = body[:len(body)/2]
				}
				res := &http.Response{StatusCode: 200, Header: make(http.Header), Body: io.NopCloser(bytes.NewReader(body))}
				if offset > 0 {
					res.StatusCode = 206
					res.Header.Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", offset, len(payload)-1, len(payload)))
				}
				return res, nil
			})}
			ctx := context.WithValue(context.Background(), peerDriveConnectionKey{}, "fixture-account")
			var done, transferred int64
			err = s.streamDriveFile(ctx, file, f, func(n int64, reused bool) error {
				done += n
				if !reused {
					transferred += n
				}
				return nil
			})
			bad := strings.HasPrefix(mode, "changed") || mode == "corrupt-prefix"
			if bad {
				if !errors.Is(err, ErrConflict) {
					t.Fatalf("expected conflict, got %v", err)
				}
			} else if mode == "truncated" {
				if !errors.Is(err, io.ErrUnexpectedEOF) {
					t.Fatal(err)
				}
				offset = len(payload) / 2
				done, transferred = 0, 0
				err = s.streamDriveFile(ctx, file, f, func(n int64, reused bool) error {
					done += n
					if !reused {
						transferred += n
					}
					return nil
				})
				if err != nil || done != f.Size || transferred != int64(len(payload)-offset) {
					t.Fatal("interrupted stream did not resume", done, transferred, err)
				}
				actual, readErr := os.ReadFile(file.Name())
				if readErr != nil || !bytes.Equal(actual, payload) {
					t.Fatal("retried bytes differ", readErr)
				}
			} else {
				if err != nil {
					t.Fatal(err)
				}
				if done != int64(len(payload)) || transferred != int64(len(payload)-offset) {
					t.Fatal(done, transferred)
				}
				actual, err := os.ReadFile(file.Name())
				if err != nil || !bytes.Equal(actual, payload) {
					t.Fatal("resumed bytes differ", err)
				}
			}
			wantDownloads := 1
			maxMetadata := 2
			if mode == "truncated" {
				wantDownloads, maxMetadata = 2, 3
			}
			if mode == "complete" || mode == "empty" || mode == "changed-before" {
				wantDownloads = 0
			}
			if downloads != wantDownloads || metadata > maxMetadata {
				t.Fatalf("metadata=%d downloads=%d; requests must not scale with chunks", metadata, downloads)
			}
		})
	}
}

type contextDriveBody struct {
	ctx    context.Context
	closed *atomic.Int32
	prefix int
}

func (b *contextDriveBody) Read(p []byte) (int, error) {
	if b.prefix > 0 {
		n := min(len(p), b.prefix)
		clear(p[:n])
		b.prefix -= n
		return n, nil
	}
	<-b.ctx.Done()
	return 0, b.ctx.Err()
}
func (b *contextDriveBody) Close() error { b.closed.Add(1); return nil }

func TestDriveDownloadParallelCancellation(t *testing.T) {
	s := testNode(t, "VPS")
	grant := syntheticNativeGoogle()
	connection := "native:" + ID()
	if err := s.saveNativeGoogle(connection, grant, time.Now().Add(time.Hour).Unix()); err != nil {
		t.Fatal(err)
	}
	files := make([]File, 8)
	for i := range files {
		files[i] = File{Source: "drive", From: fmt.Sprintf("file-%d", i), To: fmt.Sprintf("folder/file-%d", i), Version: "1", Size: 512 << 10, Hash: fmt.Sprintf("sha256:%x", sha256.Sum256([]byte("x")))}
	}
	j := Job{ID: ID(), State: "running", Connection: connection, Request: CopyRequest{Items: []Item{{Source: "drive", Path: "folder"}}, Destination: Item{Source: "VPS", Path: "."}}}
	j.PeerPlan = []PeerSelection{{Item: j.Request.Items[0], Files: files}}
	if err := s.insert(j.ID, "copy", j.State, ID(), j); err != nil {
		t.Fatal(err)
	}
	root, err := s.root("VPS")
	if err != nil {
		t.Fatal(err)
	}
	defer root.Close()
	started := make(chan struct{}, 8)
	var closed atomic.Int32
	previous := googleHTTP
	t.Cleanup(func() { googleHTTP = previous })
	googleHTTP = &http.Client{Transport: roundTrip(func(r *http.Request) (*http.Response, error) {
		if r.URL.Query().Get("alt") != "media" {
			return jsonResponse(200, DriveItem{Version: "1"}), nil
		}
		started <- struct{}{}
		return &http.Response{StatusCode: 200, Header: make(http.Header), Body: &contextDriveBody{r.Context(), &closed, 256 << 10}}, nil
	})}
	ctx, cancel := context.WithCancel(context.WithValue(context.Background(), peerDriveConnectionKey{}, j.Connection))
	defer cancel()
	finished := make(chan error, 1)
	go func() { s.runJob(ctx, &j); finished <- nil }()
	for range driveDownloadWorkers {
		select {
		case <-started:
		case <-finished:
			t.Fatal("transfer stopped before opening streams", j.State, j.Error)
		case <-time.After(5 * time.Second):
			t.Fatal("parallel streams did not start")
		}
	}
	select {
	case <-started:
		t.Fatal("exceeded worker bound")
	default:
	}
	deadline := time.Now().Add(3 * time.Second)
	for {
		var saved Job
		if err := s.read(j.ID, "copy", &saved); err != nil {
			t.Fatal(err)
		}
		if saved.Done == driveDownloadWorkers*(256<<10) && saved.Speed > 0 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("periodic progress/rate checkpoint missing", saved.Done, saved.Speed)
		}
		time.Sleep(20 * time.Millisecond)
	}
	r := httptest.NewRequest("POST", "/v1/jobs/"+j.ID+"/cancel", nil)
	r.Header.Set("Authorization", "Bearer "+s.config.Token)
	w := httptest.NewRecorder()
	s.Handler().ServeHTTP(w, r)
	if w.Code != 200 {
		t.Fatal(w.Code, w.Body.String())
	}
	select {
	case err := <-finished:
		if err != nil || j.State != "cancelled" {
			t.Fatal(err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("cancellation did not stop all streams")
	}
	if closed.Load() != driveDownloadWorkers {
		t.Fatal("stream bodies leaked", closed.Load())
	}
	if _, err := root.Stat(s.stagePath(&j)); !os.IsNotExist(err) {
		t.Fatal("cancelled staging retained", err)
	}
}

func TestDriveDownloadFolderPublishesVerifiedParallelFiles(t *testing.T) {
	s := testNode(t, "VPS")
	f := newCloudFixture(t)
	f.add("folder", "stream-folder", "application/vnd.google-apps.folder", false)
	payload := bytes.Repeat([]byte("large streamed fixture\n"), 100000)
	for i := range 8 {
		id := fmt.Sprintf("child-%d", i)
		f.add(id, id, "application/octet-stream", false)
		item := f.items[id]
		item.Parents, item.Size, item.SHA256 = []string{"folder"}, strconv.Itoa(len(payload)), fmt.Sprintf("%x", sha256.Sum256(payload))
		f.items[id], f.payloads[id] = item, payload
	}
	grant := syntheticNativeGoogle()
	grant.Access = "fixture"
	connection := "native:" + ID()
	if err := s.saveNativeGoogle(connection, grant, time.Now().Add(time.Hour).Unix()); err != nil {
		t.Fatal(err)
	}
	j := Job{ID: ID(), State: "queued", Connection: connection, Request: CopyRequest{Items: []Item{{Source: "drive", Path: "folder"}}, Destination: Item{Source: "VPS", Path: "."}}}
	if err := s.insert(j.ID, "copy", j.State, ID(), j); err != nil {
		t.Fatal(err)
	}
	if _, err := s.db.Exec("CREATE TABLE journal_writes (n INTEGER); INSERT INTO journal_writes VALUES (0); CREATE TRIGGER count_copy_writes AFTER UPDATE ON fb_operations WHEN NEW.kind='copy' BEGIN UPDATE journal_writes SET n=n+1; END;"); err != nil {
		t.Fatal(err)
	}
	previous := googleHTTP
	t.Cleanup(func() { googleHTTP = previous })
	var downloads atomic.Int32
	googleHTTP = &http.Client{Transport: roundTrip(func(r *http.Request) (*http.Response, error) {
		if r.URL.Query().Get("alt") == "media" {
			downloads.Add(1)
		}
		return f.serve(r)
	})}
	s.runJob(context.Background(), &j)
	if j.State != "completed" {
		t.Fatal(j.State, j.Error)
	}
	if downloads.Load() != 8 {
		t.Fatal("download requests scaled with chunks", downloads.Load())
	}
	if j.Done != int64(8*len(payload)) || j.ItemsDone != 9 {
		t.Fatal(j.Done, j.ItemsDone)
	}
	for i := range 8 {
		actual, err := os.ReadFile(filepath.Join(s.config.Roots[0].Path, "stream-folder", fmt.Sprintf("child-%d", i)))
		if err != nil || !bytes.Equal(actual, payload) {
			t.Fatal("published bytes differ", err)
		}
	}
	var writes int
	if err := s.db.QueryRow("SELECT n FROM journal_writes").Scan(&writes); err != nil {
		t.Fatal(err)
	}
	if writes >= 40 {
		t.Fatal("journal writes scaled with chunks", writes)
	}
	if _, _, err := s.nativeGoogle(connection); err == nil {
		t.Fatal("job credential retained")
	}
	t.Logf("%d bytes: %d download requests, %d journal writes", j.Done, downloads.Load(), writes)
}
