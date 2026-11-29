package service

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

func openReadSession(t *testing.T, server *httptest.Server, token string) *websocket.Conn {
	t.Helper()
	header := http.Header{"Authorization": {"Bearer " + token}}
	conn, response, err := websocket.DefaultDialer.Dial("ws"+strings.TrimPrefix(server.URL, "http")+"/v1/fs/session", header)
	if err != nil {
		t.Fatalf("open session: %v (%v)", err, response)
	}
	t.Cleanup(func() { conn.Close() })
	conn.SetReadDeadline(time.Now().Add(5 * time.Second))
	return conn
}
func readReply(t *testing.T, conn *websocket.Conn) sessionResponse {
	t.Helper()
	var response sessionResponse
	if err := conn.ReadJSON(&response); err != nil {
		t.Fatal(err)
	}
	return response
}
func TestReadSessionAuthenticationAndOrigin(t *testing.T) {
	s, _ := filesystemFixture(t)
	server := httptest.NewServer(s.Handler())
	defer server.Close()
	endpoint := "ws" + strings.TrimPrefix(server.URL, "http") + "/v1/fs/session"
	for _, header := range []http.Header{
		{}, {"Authorization": {"Bearer wrong"}},
		{"Authorization": {"Bearer " + s.config.Token}, "Origin": {"https://other.example"}},
	} {
		conn, response, err := websocket.DefaultDialer.Dial(endpoint, header)
		if conn != nil {
			conn.Close()
		}
		if err == nil || response == nil || (response.StatusCode != 401 && response.StatusCode != 403) {
			t.Fatalf("unexpected handshake: %v %v", response, err)
		}
	}
}
func TestReadSessionMultiplexingAndHTTPParity(t *testing.T) {
	s, base := filesystemFixture(t)
	if err := os.WriteFile(filepath.Join(base, "a+b.txt"), []byte("example"), 0600); err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(s.Handler())
	defer server.Close()
	conn := openReadSession(t, server, s.config.Token)
	requests := []sessionRequest{
		{"sources", "/v1/fs/sources", nil},
		{"file", "/v1/fs/resources", map[string]string{"source": "samba", "path": "/a+b.txt"}},
		{"missing", "/v1/fs/resources", map[string]string{"source": "samba", "path": "/missing"}},
		{"escape", "/v1/fs/resources", map[string]string{"source": "samba", "path": "/../outside"}},
		{"mutation", "/v1/fs/folders", nil},
		{"media", "/v1/fs/content", nil},
	}
	for _, request := range requests {
		if err := conn.WriteJSON(request); err != nil {
			t.Fatal(err)
		}
	}
	seen := map[string]sessionResponse{}
	for range requests {
		response := readReply(t, conn)
		if _, ok := seen[response.ID]; ok {
			t.Fatal("duplicate response", response.ID)
		}
		seen[response.ID] = response
	}
	for _, id := range []string{"sources", "file"} {
		if seen[id].Status != 200 {
			t.Fatal(id, seen[id])
		}
	}
	for _, id := range []string{"escape", "mutation", "media"} {
		if seen[id].Status < 400 {
			t.Fatal(id, seen[id])
		}
	}
	if seen["missing"].Status != 404 {
		t.Fatal(seen["missing"])
	}
	expected := fsRequest(t, s, "GET", "resources", "/a+b.txt", nil, nil)
	var a, b any
	if err := json.Unmarshal(expected.Body.Bytes(), &a); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(seen["file"].Body, &b); err != nil {
		t.Fatal(err)
	}
	encodedA, _ := json.Marshal(a)
	encodedB, _ := json.Marshal(b)
	if !bytes.Equal(encodedA, encodedB) {
		t.Fatal("WebSocket and HTTP resource differ")
	}
	// A persistent socket must not keep the global vault read gate locked.
	locked := make(chan struct{})
	go func() { s.vaultGate.Lock(); s.vaultGate.Unlock(); close(locked) }()
	select {
	case <-locked:
	case <-time.After(time.Second):
		t.Fatal("idle socket blocks vault locking")
	}
}
func TestReadSessionRechecksAccessAndReconnects(t *testing.T) {
	s, base := filesystemFixture(t)
	server := httptest.NewServer(s.Handler())
	defer server.Close()
	conn := openReadSession(t, server, s.config.Token)
	request := sessionRequest{"first", "/v1/fs/resources", map[string]string{"source": "samba", "path": "/later.txt"}}
	conn.WriteJSON(request)
	if response := readReply(t, conn); response.Status != 404 {
		t.Fatal(response)
	}
	if err := os.WriteFile(filepath.Join(base, "later.txt"), []byte("new"), 0600); err != nil {
		t.Fatal(err)
	}
	request.ID = "second"
	conn.WriteJSON(request)
	if response := readReply(t, conn); response.Status != 200 {
		t.Fatal(response)
	}
	conn.Close()
	next := openReadSession(t, server, s.config.Token)
	request.ID = "reconnect"
	next.WriteJSON(request)
	if response := readReply(t, next); response.Status != 200 || response.ID != "reconnect" {
		t.Fatal(response)
	}
}
func TestReadSessionResponseLimit(t *testing.T) {
	writer := &sessionWriter{header: make(http.Header)}
	chunk := bytes.Repeat([]byte("x"), 1<<20)
	for range 32 {
		if _, err := writer.Write(chunk); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := writer.Write([]byte("x")); err == nil {
		t.Fatal("response exceeded limit")
	}
}

func TestReadSessionUsesFreshVaultState(t *testing.T) {
	s, base := filesystemFixture(t)
	s.vaults = &vaultManager{mountCheck: func(VaultConfig) bool { return true }, states: []*vaultState{
		{config: VaultConfig{ID: "private", Source: "samba", Mount: base}, unlocked: true},
	}}
	if err := os.WriteFile(filepath.Join(base, "secret.txt"), []byte("secret"), 0600); err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(s.Handler())
	defer server.Close()
	conn := openReadSession(t, server, s.config.Token)
	message := sessionRequest{"open", "/v1/fs/resources", map[string]string{"source": "samba", "path": "/secret.txt"}}
	if err := conn.WriteJSON(message); err != nil {
		t.Fatal(err)
	}
	if response := readReply(t, conn); response.Status != 200 {
		t.Fatal(response)
	}
	s.vaultGate.Lock()
	s.vaults.mu.Lock()
	s.vaults.states[0].unlocked = false
	s.vaults.mu.Unlock()
	s.vaultGate.Unlock()
	message.ID = "locked"
	if err := conn.WriteJSON(message); err != nil {
		t.Fatal(err)
	}
	response := readReply(t, conn)
	if response.Status < 400 || bytes.Contains(response.Body, []byte("secret.txt")) {
		t.Fatalf("locked metadata leaked: %+v", response)
	}
}
