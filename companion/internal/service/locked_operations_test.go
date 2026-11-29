package service

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestFilesystemOperationsWithLockedFoldersAndPartialPolicies(t *testing.T) {
	for _, cache := range []string{"missing", "stale", "ready"} {
		t.Run(cache, func(t *testing.T) {
			s := testNode(t, "samba")
			s.vaults = testVaultService().vaults
			s.config.Roots = append(s.config.Roots, Root{Name: "Protected", Path: t.TempDir()})
			base := s.config.Roots[0].Path
			locked := ArchiveLink{ID: ID(), Library: ArchiveEndpoint{Source: "Protected", Vault: "archive", Path: "/private-library"}, Archive: ArchiveEndpoint{Source: "samba", Path: "/readonly"}}
			ordinary := ArchiveLink{ID: ID(), Library: ArchiveEndpoint{Source: "samba", Path: "/library"}, Archive: ArchiveEndpoint{Source: "samba", Path: "/other-archive"}}
			for _, link := range []ArchiveLink{locked, ordinary} {
				if err := s.insert(link.ID, "archiveLink", "linked", "", link); err != nil {
					t.Fatal(err)
				}
			}
			s.cacheArchivePolicies([]ArchiveLink{locked, ordinary})
			switch cache {
			case "missing":
				if _, err := s.db.Exec("DELETE FROM fb_operations WHERE id=?", "policy-"+ordinary.ID); err != nil {
					t.Fatal(err)
				}
			case "stale":
				ordinary.Library.Path = "/new-library"
				if err := s.save(ordinary.ID, "archiveLink", "linked", ordinary); err != nil {
					t.Fatal(err)
				}
			}
			s.vaults.states[0].unlocked = false
			if _, err := s.archiveLinks(); !errors.Is(err, ErrVaultLocked) {
				t.Fatal("fixture must contain unreadable protected metadata", err)
			}
			check := func(method, route, path, body string, headers map[string]string, status int) string {
				t.Helper()
				out := fsRequest(t, s, method, route, path, strings.NewReader(body), headers)
				if out.Code != status {
					t.Fatalf("%s %s %s: %d %s", method, route, path, out.Code, out.Body.String())
				}
				return out.Body.String()
			}
			check("POST", "content", "/upload.txt", "ordinary upload", nil, 201)
			check("POST", "folders", "/Docs", "", nil, 201)
			check("POST", "content", "/Docs/file.txt", "first", nil, 201)
			var entry filesystemEntry
			if err := json.Unmarshal([]byte(check("GET", "resources", "/Docs/file.txt", "", nil, 200)), &entry); err != nil {
				t.Fatal(err)
			}
			check("PUT", "content", "/Docs/file.txt", "edited", map[string]string{"If-Match": `"` + entry.Revision + `"`}, 201)
			if got := check("GET", "content", "/Docs/file.txt", "", nil, 200); got != "edited" {
				t.Fatal(got)
			}
			check("POST", "move", "/", `{"source":"samba","from":"/Docs/file.txt","to":"/Docs/renamed.txt"}`, nil, 204)
			if _, err := os.Stat(filepath.Join(base, "Docs", "renamed.txt")); err != nil {
				t.Fatal(err)
			}
			route := "uploads/12345678-1234-1234-1234-123456789abc"
			check("POST", route, "/Docs/movie.mp4", `{"size":3}`, nil, 200)
			check("PUT", route, "/Docs/movie.mp4", "abc", map[string]string{"Content-Range": "bytes 0-2/3"}, 200)
			check("POST", route+"/complete", "/Docs/movie.mp4", "", nil, 200)
			check("POST", route+"/complete", "/Docs/movie.mp4", "", nil, 200)
			check("DELETE", route, "/Docs/movie.mp4", "", nil, 204)
			if got := check("GET", "content", "/Docs/movie.mp4", "", nil, 200); got != "abc" {
				t.Fatal(got)
			}
			trashed, err := s.trash(Item{Source: "samba", Path: "/Docs/renamed.txt"}, ID())
			if err != nil {
				t.Fatal("ordinary delete blocked", err)
			}
			if err = s.restore(trashed.ID); err != nil {
				t.Fatal("ordinary restore blocked", err)
			}
			check("GET", "content", "/Docs/renamed.txt", "", nil, 200)
			check("POST", "content", "/readonly/new.txt", "blocked", nil, 403)
			check("POST", "content", "/other-archive/new.txt", "blocked", nil, 403)
			for _, method := range []string{"GET", "POST"} {
				out := archiveRequest(s, method, "/v1/fs/content?source=Protected&path=/secret.txt", "blocked")
				if out.Code != 409 {
					t.Fatal("protected access admitted", method, out.Code, out.Body.String())
				}
			}
			if err := s.guardArchiveWrite("samba", "/readonly/new.txt", false); !errors.Is(err, ErrArchiveReadOnly) {
				t.Fatal("locked Library lost archive protection", err)
			}
			if err := s.guardArchiveWrite("samba", "/other-archive/new.txt", false); !errors.Is(err, ErrArchiveReadOnly) {
				t.Fatal("recovered link lost archive protection", err)
			}
			if _, err := s.cachedArchivePolicies(); err != nil {
				t.Fatal("policy recovery was not durable", err)
			}
			var repaired []byte
			if err := s.db.QueryRow("SELECT body FROM fb_operations WHERE id=?", "policy-"+ordinary.ID).Scan(&repaired); err != nil {
				t.Fatal("missing repaired cache", err)
			}
			var policy archivePolicy
			if err := json.Unmarshal(repaired, &policy); err != nil || policy.Library.Path != ordinary.Library.Path {
				t.Fatal("cache did not retain current routing", string(repaired), err)
			}
		})
	}
}
