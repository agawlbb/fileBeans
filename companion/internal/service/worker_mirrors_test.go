package service

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
)

func TestBackgroundMirrorsSendOnlyChangesAndRetryUnacknowledgedData(t *testing.T) {
	library, archive, _ := archivePeers(t)
	var calls atomic.Int64
	var reject atomic.Bool
	handler := archive.Handler()
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/v1/peer/archive" {
			raw, err := io.ReadAll(r.Body)
			if err != nil {
				t.Error(err)
				return
			}
			r.Body.Close()
			r.Body = io.NopCloser(bytes.NewReader(raw))
			var request archivePeerRequest
			if json.Unmarshal(raw, &request) == nil && request.Operation == "mirrors" {
				calls.Add(1)
				if reject.Load() {
					w.WriteHeader(503)
					return
				}
			}
		}
		handler.ServeHTTP(w, r)
	}))
	defer server.Close()
	p := testPeer(server, "pi", "Samba", archive.config.Token)
	p.ArchiveKey = archive.config.ArchivePeerKey
	library.config.Peers = []PeerConfig{p}
	ctx := t.Context()
	for range 10 {
		if err := library.syncArchiveMirrorChanges(ctx); err != nil {
			t.Fatal(err)
		}
	}
	if calls.Load() != 1 {
		t.Fatal("unchanged background mirror was resent", calls.Load())
	}
	for _, s := range []*Service{library, archive} {
		if err := os.Mkdir(filepath.Join(s.config.Roots[0].Path, "photos"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	out := archiveRequest(library, "POST", "/v1/archive-links", `{"library":{"source":"VPS","path":"/photos"},"archive":{"source":"Samba","path":"/photos"}}`)
	if out.Code != 201 {
		t.Fatal(out.Code, out.Body.String())
	}
	var link ArchiveLink
	if err := json.Unmarshal(out.Body.Bytes(), &link); err != nil {
		t.Fatal(err)
	}
	for range 10 {
		if err := library.syncArchiveMirrorChanges(ctx); err != nil {
			t.Fatal(err)
		}
	}
	if calls.Load() != 2 {
		t.Fatal("changed policy missing or repeatedly delivered", calls.Load())
	}
	var before, after int64
	archive.db.QueryRow("SELECT total_changes()").Scan(&before)
	if err := library.syncArchiveMirrors(ctx); err != nil {
		t.Fatal(err)
	}
	archive.db.QueryRow("SELECT total_changes()").Scan(&after)
	if after != before {
		t.Fatal("unchanged authoritative replay rewrote mirror rows", before, after)
	}
	// A new peer boot invalidates successful delivery receipts. Failed sends
	// must not suppress the next retry, even with identical source records.
	library.observeWorkerPeer(protectionSyncSnapshot{Boot: ID(), State: "locked"})
	reject.Store(true)
	if err := library.syncArchiveMirrorChanges(ctx); err == nil {
		t.Fatal("unavailable peer treated as acknowledged")
	}
	reject.Store(false)
	if err := library.syncArchiveMirrorChanges(ctx); err != nil {
		t.Fatal(err)
	}
	count := calls.Load()
	if err := library.syncArchiveMirrorChanges(ctx); err != nil || calls.Load() != count {
		t.Fatal("successful retry did not settle", err, calls.Load(), count)
	}
	out = archiveRequest(library, "DELETE", "/v1/archive-links/"+link.ID, "")
	if out.Code != 204 {
		t.Fatal(out.Code, out.Body.String())
	}
	if err := archive.guardArchiveWrite("Samba", "photos/new.txt", false); err != nil {
		t.Fatal("unlink was not mirrored", err)
	}
}
