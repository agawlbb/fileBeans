package service

import (
	"bytes"
	"context"
	"encoding/json"
	"filebeans/companion/protection"
	"image"
	"image/jpeg"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func castCall(s *Service, method, path string, data []byte, auth bool, headers map[string]string) *httptest.ResponseRecorder {
	r := httptest.NewRequest(method, path, bytes.NewReader(data))
	if auth {
		r.Header.Set("Authorization", "Bearer "+s.config.Token)
	}
	for key, value := range headers {
		r.Header.Set(key, value)
	}
	w := httptest.NewRecorder()
	s.Handler().ServeHTTP(w, r)
	return w
}
func castFixture(t *testing.T) (*Service, string, string) {
	s, base := filesystemFixture(t)
	t.Cleanup(s.cast.close)
	file := filepath.Join(base, "movie.mp4")
	if err := os.WriteFile(file, []byte("0123456789"), 0600); err != nil {
		t.Fatal(err)
	}
	info, _ := os.Stat(file)
	return s, base, filesystemRevision(info)
}
func createTestCast(t *testing.T, s *Service, revision string) castResponse {
	t.Helper()
	data, _ := json.Marshal(castRequest{Source: "samba", Path: "/movie.mp4", Revision: revision})
	w := castCall(s, "POST", "/v1/cast/sessions", data, true, nil)
	if w.Code != 201 {
		t.Fatalf("create: %d %s", w.Code, w.Body.String())
	}
	var grant castResponse
	if err := json.Unmarshal(w.Body.Bytes(), &grant); err != nil {
		t.Fatal(err)
	}
	return grant
}
func TestCastRangesRevocationAndRestart(t *testing.T) {
	s, _, revision := castFixture(t)
	g := createTestCast(t, s, revision)
	w := castCall(s, "GET", g.MediaPath, nil, false, map[string]string{"Range": "bytes=3-6"})
	if w.Code != 206 || w.Body.String() != "3456" || w.Header().Get("Content-Range") != "bytes 3-6/10" || w.Header().Get("Content-Type") != "video/mp4" {
		t.Fatal(w.Code, w.Header(), w.Body.String())
	}
	if w.Header().Get("Cache-Control") != "no-store" || w.Header().Get("Access-Control-Allow-Origin") != "*" {
		t.Fatal(w.Header())
	}
	w = castCall(s, "HEAD", g.MediaPath, nil, false, nil)
	if w.Code != 200 || w.Body.Len() != 0 {
		t.Fatal(w.Code)
	}
	w = castCall(s, "DELETE", g.RevokePath, nil, false, nil)
	if w.Code != 204 {
		t.Fatal(w.Code)
	}
	if w = castCall(s, "GET", g.MediaPath, nil, false, nil); w.Code != 404 {
		t.Fatal("revoked grant served", w.Code)
	}
	if len(s.cast.sessions) != 0 {
		t.Fatal("grant retained")
	}
	g = createTestCast(t, s, revision)
	s.cast.close()
	if w = castCall(s, "GET", g.MediaPath, nil, false, nil); w.Code != 404 {
		t.Fatal("shutdown retained grant")
	}
}
func TestCastAuthenticationRevisionAndBoundaries(t *testing.T) {
	s, base, revision := castFixture(t)
	data, _ := json.Marshal(castRequest{Source: "samba", Path: "/movie.mp4", Revision: revision})
	if w := castCall(s, "POST", "/v1/cast/sessions", data, false, nil); w.Code != 401 {
		t.Fatal(w.Code)
	}
	if w := castCall(s, "DELETE", "/v1/cast/sessions/arbitrary", nil, false, nil); w.Code != 401 {
		t.Fatal(w.Code)
	}
	os.MkdirAll(filepath.Join(base, "Private"), 0700)
	os.WriteFile(filepath.Join(base, "Private", "secret.mp4"), []byte("private"), 0600)
	os.Symlink("Private/secret.mp4", filepath.Join(base, "alias.mp4"))
	s.config.Vaults = []VaultConfig{{Source: "samba", Path: "/Private"}}
	for _, path := range []string{"/Private/secret.mp4", "/alias.mp4", "/../movie.mp4", "/Trash/movie.mp4", "/"} {
		data, _ := json.Marshal(castRequest{Source: "samba", Path: path, Revision: revision})
		if w := castCall(s, "POST", "/v1/cast/sessions", data, true, nil); w.Code == 201 {
			t.Fatal("unsafe cast", path)
		}
	}
	for _, source := range []string{"drive", "upload", "missing"} {
		data, _ := json.Marshal(castRequest{Source: source, Path: "/movie.mp4", Revision: revision})
		if w := castCall(s, "POST", "/v1/cast/sessions", data, true, nil); w.Code == 201 {
			t.Fatal("unsafe source", source)
		}
	}
	g := createTestCast(t, s, revision)
	if w := castCall(s, "GET", g.MediaPath+"wrong", nil, false, nil); w.Code != 404 {
		t.Fatal("wrong token", w.Code)
	}
	if w := castCall(s, "DELETE", g.RevokePath+"wrong", nil, false, nil); w.Code != 204 {
		t.Fatal(w.Code)
	}
	if w := castCall(s, "GET", g.MediaPath, nil, false, nil); w.Code != 200 {
		t.Fatal("wrong token revoked grant")
	}
	s.cast.mu.Lock()
	s.cast.sessions[g.ID].expires = time.Now().Add(-time.Second)
	s.cast.mu.Unlock()
	if w := castCall(s, "GET", g.MediaPath, nil, false, nil); w.Code != 404 {
		t.Fatal("expired grant", w.Code)
	}
	g = createTestCast(t, s, revision)
	os.WriteFile(filepath.Join(base, "movie.mp4"), []byte("replacement file"), 0600)
	if w := castCall(s, "GET", g.MediaPath, nil, false, nil); w.Code != 404 {
		t.Fatal("replacement leaked", w.Code)
	}
}
func TestCastImageBoundedAndOriginalUnchanged(t *testing.T) {
	s, base, _ := castFixture(t)
	var imageData bytes.Buffer
	jpeg.Encode(&imageData, image.NewRGBA(image.Rect(0, 0, 32, 24)), nil)
	original := imageData.Bytes()
	file := filepath.Join(base, "photo.jpg")
	os.WriteFile(file, original, 0600)
	info, _ := os.Stat(file)
	route := "/v1/cast/sessions?" + url.Values{"image": {"true"}, "source": {"samba"}, "path": {"/photo.jpg"}, "revision": {filesystemRevision(info)}}.Encode()
	for _, data := range [][]byte{[]byte("invalid"), original[:len(original)/2], bytes.Repeat([]byte("x"), castImageLimit+1)} {
		if w := castCall(s, "POST", route, data, true, nil); w.Code == 201 {
			t.Fatal("invalid image accepted")
		}
	}
	var large bytes.Buffer
	jpeg.Encode(&large, image.NewRGBA(image.Rect(0, 0, 1281, 20)), nil)
	if w := castCall(s, "POST", route, large.Bytes(), true, nil); w.Code == 201 {
		t.Fatal("oversize dimensions")
	}
	w := castCall(s, "POST", route, original, true, nil)
	if w.Code != 201 {
		t.Fatal(w.Code, w.Body.String())
	}
	var g castResponse
	json.Unmarshal(w.Body.Bytes(), &g)
	w = castCall(s, "GET", g.MediaPath, nil, false, nil)
	if w.Code != 200 || !bytes.Equal(w.Body.Bytes(), original) {
		t.Fatal("rendition failed", w.Code)
	}
	after, _ := os.ReadFile(file)
	latest, _ := os.Stat(file)
	if !bytes.Equal(after, original) || filesystemRevision(latest) != filesystemRevision(info) {
		t.Fatal("source changed")
	}
	castCall(s, "DELETE", "/v1/cast/sessions/"+g.ID, nil, true, nil)
	if len(s.cast.sessions) != 0 {
		t.Fatal("image retained")
	}
}
func TestCastReceiverAllowsCAFStartup(t *testing.T) {
	auth, public := http.NewServeMux(), http.NewServeMux()
	new(Service).castRoutes(auth, public)
	w := httptest.NewRecorder()
	public.ServeHTTP(w, httptest.NewRequest("GET", "/cast/receiver/index.html", nil))
	if w.Code != http.StatusOK {
		t.Fatal(w.Code)
	}
	var scripts, connections []string
	for _, directive := range strings.Split(w.Header().Get("Content-Security-Policy"), ";") {
		fields := strings.Fields(directive)
		if len(fields) > 0 && fields[0] == "script-src" {
			scripts = fields[1:]
		}
		if len(fields) > 0 && fields[0] == "connect-src" {
			connections = fields[1:]
		}
	}
	// Verify both the entry SDK and its dynamically loaded player can execute.
	for _, source := range []string{"'self'", "https://www.gstatic.com", "https://ajax.googleapis.com"} {
		found := false
		for _, allowed := range scripts {
			found = found || source == allowed
		}
		if !found {
			t.Errorf("CAF script source %s blocked by %v", source, scripts)
		}
	}
	if len(scripts) != 3 {
		t.Fatalf("unexpected script permissions: %v", scripts)
	}
	localIPC := false
	for _, allowed := range connections {
		localIPC = localIPC || allowed == "ws://localhost:8008/v2/ipc"
	}
	if !localIPC || len(connections) != 4 {
		t.Fatalf("CAF needs its scoped local IPC connection: %v", connections)
	}
}

func TestCastSessionLimitAndReceiverAssets(t *testing.T) {
	s, _, revision := castFixture(t)
	for i := 0; i < castSessionLimit; i++ {
		createTestCast(t, s, revision)
	}
	data, _ := json.Marshal(castRequest{Source: "samba", Path: "/movie.mp4", Revision: revision})
	if w := castCall(s, "POST", "/v1/cast/sessions", data, true, nil); w.Code != 429 {
		t.Fatal("limit", w.Code)
	}
	for _, asset := range []string{"index.html", "receiver.mjs", "icon.png"} {
		w := castCall(s, "GET", "/cast/receiver/"+asset, nil, false, nil)
		if w.Code != 200 || w.Body.Len() == 0 {
			t.Fatal("asset", asset, w.Code)
		}
	}
	if w := castCall(s, "GET", "/cast/receiver/receiver.test.mjs", nil, false, nil); w.Code != 404 {
		t.Fatal("test served")
	}
	if w := castCall(s, http.MethodOptions, "/cast/media/a/b", nil, false, nil); w.Code != 204 {
		t.Fatal(w.Code)
	}
	if strings.Contains(string(mustReceiver(t)), "localStorage") {
		t.Fatal("persistent media state")
	}
}
func mustReceiver(t *testing.T) []byte {
	t.Helper()
	b, e := castReceiver.ReadFile("castreceiver/receiver.mjs")
	if e != nil {
		t.Fatal(e)
	}
	return b
}

func TestCastRevocationStopsInFlightWrites(t *testing.T) {
	cancelled := make(chan struct{})
	out := httptest.NewRecorder()
	w := castWriter{ResponseWriter: out, ctx: httptest.NewRequest("GET", "/", nil).Context(), cancelled: cancelled, expires: time.Now().Add(time.Hour)}
	if _, err := w.Write([]byte("before")); err != nil {
		t.Fatal(err)
	}
	close(cancelled)
	if _, err := w.Write([]byte("secret")); err == nil {
		t.Fatal("revoked stream continued")
	}
	if out.Body.String() != "before" {
		t.Fatal(out.Body.String())
	}
}

func TestCastOrdinaryActivityUnavailable(t *testing.T) {
	s, _, revision := castFixture(t)
	grant := createTestCast(t, s, revision)
	if grant.ActivityPath != "" {
		t.Fatal("ordinary cast gained an activity timer")
	}
	if w := castCall(s, "POST", grant.RevokePath+"/activity", nil, false, nil); w.Code != 404 {
		t.Fatal(w.Code)
	}
}

func TestCastProtectedMediaAndActivity(t *testing.T) {
	if os.Getenv("FILEBEANS_TEST_FUSE") != "1" {
		t.Skip("isolated FUSE runtime required")
	}
	b := testBroker(t)
	b.config.Fusermount = "/test-tools/fusermount3"
	b.config.Gocryptfs = os.Getenv("FILEBEANS_TEST_GOCRYPTFS")
	b.manager.memoryCheck = func() error { return nil }
	entry, err := b.reserve("disk", "/", "Private", "synthetic-cast-private")
	if err != nil {
		t.Fatal(err)
	}
	if err = b.open(entry, bytes.Repeat([]byte("k"), 32)); err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		r = r.WithContext(context.WithValue(r.Context(), brokerPeer{}, b.config.ControlUID))
		b.handler().ServeHTTP(w, r)
	}))
	defer server.Close()
	guard, err := protection.New(b.config.Runtime, map[string]string{"disk": b.config.Roots[0].Path})
	if err != nil {
		t.Fatal(err)
	}
	client := newBrokerClient(b.config.Runtime, b.config.Roots)
	client.client.Transport = &http.Transport{DialContext: func(ctx context.Context, _, _ string) (net.Conn, error) {
		return (&net.Dialer{}).DialContext(ctx, "tcp", strings.TrimPrefix(server.URL, "http://"))
	}}
	defer client.close()
	s := &Service{config: Config{Token: strings.Repeat("t", 32), Roots: b.config.Roots, Filesystem: FilesystemConfig{Enabled: true}},
		vaults: &vaultManager{guard: guard, remote: client}}
	defer s.cast.close()
	var photo bytes.Buffer
	if err = jpeg.Encode(&photo, image.NewRGBA(image.Rect(0, 0, 32, 24)), nil); err != nil {
		t.Fatal(err)
	}
	grants := []castResponse{}
	for _, name := range []string{"movie.mp4", "music.m4a", "photo.jpg"} {
		content := []byte("0123456789")
		if strings.HasSuffix(name, "jpg") {
			content = photo.Bytes()
		}
		path := filepath.Join(b.publicPath(entry), name)
		if err = os.WriteFile(path, content, 0600); err != nil {
			t.Fatal(err)
		}
		st, _ := os.Stat(path)
		data, _ := json.Marshal(castRequest{Source: "disk", Path: "/Private/" + name, Revision: filesystemRevision(st)})
		route := "/v1/cast/sessions"
		if strings.HasSuffix(name, "jpg") {
			route += "?" + url.Values{"source": {"disk"}, "path": {"/Private/" + name}, "revision": {filesystemRevision(st)}, "image": {"true"}}.Encode()
			data = photo.Bytes()
		}
		w := castCall(s, "POST", route, data, true, nil)
		if w.Code != 201 {
			t.Fatal(name, w.Code, w.Body.String())
		}
		var g castResponse
		if err = json.Unmarshal(w.Body.Bytes(), &g); err != nil {
			t.Fatal(err)
		}
		if g.ActivityPath != g.RevokePath+"/activity" {
			t.Fatal("missing protected activity URL")
		}
		grants = append(grants, g)
		if w = castCall(s, "GET", g.MediaPath, nil, false, map[string]string{"Range": "bytes=0-3"}); w.Code != 206 {
			t.Fatal(name, w.Code, w.Body.String())
		}
		if _, _, err = s.hostingRoot(Item{Source: "disk", Path: "/Private/" + name}); err == nil {
			t.Fatal("public hosting restriction changed")
		}
		before := b.datasetActivity
		if w = castCall(s, "POST", g.ActivityPath+"wrong", nil, false, nil); w.Code != 404 {
			t.Fatal("wrong activity token", w.Code)
		}
		if !b.datasetActivity.Equal(before) {
			t.Fatal("invalid grant changed activity")
		}
		if w = castCall(s, "POST", g.ActivityPath, nil, false, nil); w.Code != 204 {
			t.Fatal("activity", w.Code, w.Body.String())
		}
		if !b.datasetActivity.After(before) {
			t.Fatal("protected activity not recorded")
		}
		after, _ := os.ReadFile(path)
		if !bytes.Equal(after, content) {
			t.Fatal("original changed")
		}
	}
	// Requests hold no session-long lease: a manual lock can complete.
	if w := brokerRequest(b, &b.config.ControlUID, "POST", "/v1/protection/lock", ""); w.Code != 200 {
		t.Fatal("cast pinned mount", w.Code, w.Body.String())
	}
	before := b.datasetActivity
	for _, g := range grants {
		if w := castCall(s, "GET", g.MediaPath, nil, false, nil); w.Code != 404 {
			t.Fatal("locked media served", w.Code)
		}
		if w := castCall(s, "POST", g.ActivityPath, nil, false, nil); w.Code != 404 {
			t.Fatal("locked activity accepted", w.Code)
		}
		castCall(s, "DELETE", g.RevokePath, nil, false, nil)
		if w := castCall(s, "POST", g.ActivityPath, nil, false, nil); w.Code != 404 {
			t.Fatal("revoked activity accepted", w.Code)
		}
	}
	if !b.datasetActivity.Equal(before) {
		t.Fatal("locked grant extended inactivity")
	}
}
