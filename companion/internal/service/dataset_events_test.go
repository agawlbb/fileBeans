package service

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

func TestDatasetEventsAuthenticationAndOrigin(t *testing.T) {
	s, _ := filesystemFixture(t)
	server := httptest.NewServer(s.Handler())
	defer server.Close()
	endpoint := "ws" + strings.TrimPrefix(server.URL, "http") + "/v1/datasets/events"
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

func TestDatasetEventsSnapshotIdleMutationAndReconnect(t *testing.T) {
	s, _ := filesystemFixture(t) // deliberately no SQL connection
	server := httptest.NewServer(s.Handler())
	defer server.Close()
	endpoint := "ws" + strings.TrimPrefix(server.URL, "http") + "/v1/datasets/events"
	open := func() *websocket.Conn {
		conn, _, err := websocket.DefaultDialer.Dial(endpoint, http.Header{"Authorization": {"Bearer " + s.config.Token}})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { conn.Close() })
		conn.SetReadDeadline(time.Now().Add(3 * time.Second))
		var event map[string]string
		if err := conn.ReadJSON(&event); err != nil || len(event) != 1 || event["type"] != "datasets_changed" {
			t.Fatalf("initial invalidation: %v %v", event, err)
		}
		return conn
	}
	conn := open()
	// An idle notification connection must not prevent protected storage locking.
	unlocked := make(chan struct{})
	go func() { s.vaultGate.Lock(); s.vaultGate.Unlock(); close(unlocked) }()
	select {
	case <-unlocked:
	case <-time.After(time.Second):
		t.Fatal("event connection holds vault gate")
	}
	received := make(chan string, 1)
	go func() {
		var event map[string]string
		if conn.ReadJSON(&event) == nil {
			received <- event["type"]
		} else {
			received <- "read failed"
		}
	}()
	select {
	case event := <-received:
		t.Fatalf("idle feed produced %s", event)
	case <-time.After(100 * time.Millisecond):
	}
	// The same post-commit signal used by insert/save must wake subscribers.
	s.recordsChanged("dataset")
	select {
	case event := <-received:
		if event != "datasets_changed" {
			t.Fatal(event)
		}
	case <-time.After(time.Second):
		t.Fatal("saved dataset change was not delivered")
	}
	conn.Close()
	s.recordsChanged("dataset") // missed while disconnected
	open()                      // a new connection always requests reconciliation
}
