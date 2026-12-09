package service

import (
	"bytes"
	"encoding/json"
	"image"
	"image/jpeg"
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
