package service

import (
	"net/http"
	"net/url"
	"time"

	"github.com/gorilla/websocket"
)

// Handler dispatches here only after validating the server bearer credential.
// Invalidations contain no protected job data. Normal API reads retain vault
// checks. Waiting holds neither a vault gate nor a database connection.
func (s *Service) datasetEvents(w http.ResponseWriter, r *http.Request) {
	upgrader := websocket.Upgrader{HandshakeTimeout: 10 * time.Second, CheckOrigin: func(r *http.Request) bool {
		origin := r.Header.Get("Origin")
		if origin == "" {
			return true
		} // authenticated native/server clients
		parsed, err := url.Parse(origin)
		return err == nil && (parsed.Scheme == "https" || parsed.Scheme == "http") && parsed.Host == r.Host
	}}
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	defer conn.Close()
	conn.SetReadLimit(1024)
	conn.SetReadDeadline(time.Now().Add(75 * time.Second))
	conn.SetPongHandler(func(string) error { return conn.SetReadDeadline(time.Now().Add(75 * time.Second)) })
	done := make(chan struct{})
	go func() {
		defer close(done)
		// Read only control frames; clients do not issue application requests.
		if _, _, err := conn.ReadMessage(); err == nil {
			conn.Close()
		}
	}()
	heartbeat := time.NewTicker(25 * time.Second)
	defer heartbeat.Stop()
	for {
		// Register before sending so a concurrent mutation cannot be missed.
		changed := s.events().listen(workDataset)
		conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
		if conn.WriteJSON(map[string]string{"type": "datasets_changed"}) != nil {
			return
		}
	wait:
		for {
			select {
			case <-r.Context().Done():
				return
			case <-done:
				return
			case <-changed:
				break wait
			case <-heartbeat.C:
				if conn.WriteControl(websocket.PingMessage, nil, time.Now().Add(10*time.Second)) != nil {
					return
				}
			}
		}
	}
}
