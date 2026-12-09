package service

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
	"unicode/utf8"
)

func hostingAccessFixture(t *testing.T) (*Service, string) {
	t.Helper()
	s, root := filesystemFixture(t)
	s.config.SQLite = filepath.Join(s.config.State, "operations.sqlite")
	var err error
	s.db, err = openSQLite(s.config.SQLite)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.db.Close() })
	// Upgrade an existing operations database and preserve its contents.
	if _, err = s.db.Exec(sqliteSchema[:strings.Index(sqliteSchema, " CREATE TABLE IF NOT EXISTS fb_hosting_access")]); err != nil {
		t.Fatal(err)
	}
	if err = s.insert("existing", "fixture", "active", "", map[string]bool{"preserved": true}); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ {
		if err = MigrateConfig(s.config); err != nil {
			t.Fatal(err)
		}
	}
	var count int
	if err = s.db.QueryRow("SELECT COUNT(*) FROM fb_operations WHERE id='existing'").Scan(&count); err != nil || count != 1 {
		t.Fatal("migration changed existing operations", count, err)
	}
	return s, root
}

func TestHostingAccessDatabase(t *testing.T) {
	s, root := hostingAccessFixture(t)
	if err := os.WriteFile(filepath.Join(root, "notes.txt"), []byte("0123456789"), 0600); err != nil {
		t.Fatal(err)
	}
	created := hostingCall(s, "POST", "/v1/hosting", `{"item":{"source":"samba","path":"/notes.txt"}}`, true, nil)
	var h Hosting
	if err := json.Unmarshal(created.Body.Bytes(), &h); err != nil || created.Code != 201 {
		t.Fatal("create", created.Code, err)
	}
	for _, tc := range []struct {
		name, method, path, byteRange string
		status                        int
	}{
		{"download", "GET", h.URLPath, "", 200},
		{"head", "HEAD", h.URLPath, "", 200},
		{"range", "GET", h.URLPath, "bytes=3-5", 206},
		{"bad-range", "GET", h.URLPath, "bytes=100-200", 416},
		{"wrong-name", "GET", "/h/" + h.ID + "/wrong.txt", "", 404},
		{"missing", "GET", "/h/missing/report.txt", "", 404},
		{"unsupported-method", "POST", h.URLPath, "", 405},
		{"malformed", "GET", "/h/INVALID/report.txt", "", 404},
	} {
		t.Run(tc.name, func(t *testing.T) {
			started := time.Now().UnixMicro()
			r := httptest.NewRequest(tc.method, tc.path+"?token=do-not-log", nil)
			r.RemoteAddr = "[2001:db8::1]:1234"
			r.Header.Set("X-Forwarded-For", "198.51.100.7, 192.0.2.1")
			r.Header.Set("User-Agent", tc.name)
			r.Header.Set("Authorization", "Bearer do-not-log")
			r.Header.Set("Range", tc.byteRange)
			w := httptest.NewRecorder()
			s.Handler().ServeHTTP(w, r)
			if w.Code != tc.status {
				t.Fatal("response changed", w.Code, w.Body.String())
			}
			var id, method, remote, forwarded string
			var requested, duration, sent int64
			var status int
			err := s.db.QueryRow(`SELECT hosting_id,requested_at,method,remote_addr,forwarded_for,status_code,bytes_sent,duration_ms
				FROM fb_hosting_access WHERE user_agent=?`, tc.name).Scan(&id, &requested, &method, &remote, &forwarded, &status, &sent, &duration)
			if err != nil {
				t.Fatal("access missing", err)
			}
			wantID, _, _ := strings.Cut(strings.TrimPrefix(tc.path, "/h/"), "/")
			if tc.name == "malformed" {
				wantID = ""
			}
			if id != wantID || requested < started || requested > time.Now().UnixMicro() || method != tc.method ||
				remote != "2001:db8::1" || forwarded != "198.51.100.7, 192.0.2.1" || status != tc.status || sent != int64(w.Body.Len()) || duration < 0 {
				t.Fatalf("incorrect access row: %q %d %q %q %q %d %d %d", id, requested, method, remote, forwarded, status, sent, duration)
			}
		})
	}
	// Logs survive revocation, database reopening and repeated migrations.
	if got := hostingCall(s, "DELETE", "/v1/hosting/"+h.ID, "", true, nil); got.Code != 204 {
		t.Fatal("revoke", got.Code)
	}
	if got := hostingCall(s, "GET", h.URLPath, "", false, nil); got.Code != 404 {
		t.Fatal("revoked access", got.Code)
	}
	if err := s.db.Close(); err != nil {
		t.Fatal(err)
	}
	var err error
	s.db, err = openSQLite(s.config.SQLite)
	if err != nil {
		t.Fatal(err)
	}
	if err = s.Migrate(); err != nil {
		t.Fatal(err)
	}
	var count int
	if err = s.db.QueryRow("SELECT COUNT(*) FROM fb_hosting_access").Scan(&count); err != nil || count != 9 {
		t.Fatal("missing or duplicated accesses / management request logged", count, err)
	}
	t.Run("drive", func(t *testing.T) { testHostingDrive(t, s) })
	if err = s.db.QueryRow("SELECT COUNT(*) FROM fb_hosting_access WHERE hosting_id='report' AND status_code=206 AND bytes_sent=3").Scan(&count); err != nil || count != 1 {
		t.Fatal("Drive range access missing", count, err)
	}
}

type hostingInterruptedWriter struct{ *httptest.ResponseRecorder }

func (w hostingInterruptedWriter) Write(data []byte) (int, error) {
	n, _ := w.ResponseRecorder.Write(data[:2])
	return n, errors.New("client disconnected")
}

func TestHostingAccessDisconnectedClient(t *testing.T) {
	s, _ := hostingAccessFixture(t)
	ctx, cancel := context.WithCancel(context.Background())
	r := httptest.NewRequest("GET", "/h/report/report.txt", nil).WithContext(ctx)
	w := hostingInterruptedWriter{httptest.NewRecorder()}
	s.hostingAccessHandler(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		cancel()
		w.WriteHeader(http.StatusPartialContent)
		w.Write([]byte("0123456789"))
	})).ServeHTTP(w, r)
	var status int
	var sent int64
	if err := s.db.QueryRow("SELECT status_code,bytes_sent FROM fb_hosting_access").Scan(&status, &sent); err != nil || status != 206 || sent != 2 {
		t.Fatal("interrupted access not logged accurately", status, sent, err)
	}
}

func TestHostingAccessHandlerPanic(t *testing.T) {
	s, _ := hostingAccessFixture(t)
	func() {
		defer func() {
			if recover() != http.ErrAbortHandler {
				t.Fatal("access logger did not preserve handler panic")
			}
		}()
		s.hostingAccessHandler(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			panic(http.ErrAbortHandler)
		})).ServeHTTP(httptest.NewRecorder(), httptest.NewRequest("GET", "/h/report/report.txt", nil))
	}()
	var status int
	if err := s.db.QueryRow("SELECT status_code FROM fb_hosting_access").Scan(&status); err != nil || status != 500 {
		t.Fatal("aborted handler logged as success", status, err)
	}
}

func TestHostingAccessDatabaseFailure(t *testing.T) {
	s, _ := hostingAccessFixture(t)
	if _, err := s.db.Exec("DROP TABLE fb_hosting_access"); err != nil {
		t.Fatal(err)
	}
	var messages bytes.Buffer
	previous := log.Writer()
	log.SetOutput(&messages)
	defer log.SetOutput(previous)
	w := httptest.NewRecorder()
	s.hostingAccessHandler(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte("download"))
	})).ServeHTTP(w, httptest.NewRequest("GET", "/h/private-name/private-name.txt?secret=hidden", nil))
	if w.Code != 200 || w.Body.String() != "download" || !strings.Contains(messages.String(), "Public hosting access database write failed") ||
		strings.Contains(messages.String(), "private-name") || strings.Contains(messages.String(), "hidden") {
		t.Fatal("logging failure changed download or exposed request details", w.Code, messages.String())
	}
}

func TestHostingAccessHeaderLimits(t *testing.T) {
	s, _ := hostingAccessFixture(t)
	r := httptest.NewRequest("GET", "/h/missing/file.txt", nil)
	r.Header.Set("X-Forwarded-For", strings.Repeat("x", 4096))
	r.Header.Set("User-Agent", strings.Repeat("a", 1023)+"\u00e9\xff")
	s.Handler().ServeHTTP(httptest.NewRecorder(), r)
	var forwarded, agent string
	if err := s.db.QueryRow("SELECT forwarded_for,user_agent FROM fb_hosting_access").Scan(&forwarded, &agent); err != nil ||
		len(forwarded) != 1024 || len(agent) > 1024 || !utf8.ValidString(agent) {
		t.Fatal("unbounded or invalid headers", len(forwarded), len(agent), err)
	}
}
