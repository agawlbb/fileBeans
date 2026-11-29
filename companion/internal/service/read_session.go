package service

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

// Only bounded JSON reads belong on this transport. Mutations and media retain
// their HTTP semantics. Dispatch through the normal handler for every message:
// authentication, archive routing and vault gates must never be socket snapshots.
var sessionReads = map[string]bool{
	"/v1/fs/sources": true, "/v1/fs/resources": true,
	"/v1/capabilities": true, "/v1/protection": true,
	"/v1/vaults": true, "/v1/jobs": true,
}

type sessionRequest struct {
	ID    string            `json:"id"`
	Path  string            `json:"path"`
	Query map[string]string `json:"query"`
}
type sessionResponse struct {
	ID     string          `json:"id"`
	Status int             `json:"status"`
	Body   json.RawMessage `json:"body"`
}

// Bounds output even if a directory or job history is unexpectedly large.
type sessionWriter struct {
	header http.Header
	bytes.Buffer
	status   int
	overflow bool
}

func (w *sessionWriter) Header() http.Header { return w.header }
func (w *sessionWriter) WriteHeader(status int) {
	if w.status == 0 {
		w.status = status
	}
}
func (w *sessionWriter) Write(p []byte) (int, error) {
	if w.status == 0 {
		w.status = http.StatusOK
	}
	if w.Len()+len(p) > 32<<20 {
		w.overflow = true
		return 0, errors.New("session response too large")
	}
	return w.Buffer.Write(p)
}

func (s *Service) readSession(w http.ResponseWriter, r *http.Request, handler http.Handler) {
	upgrader := websocket.Upgrader{HandshakeTimeout: 10 * time.Second}
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	defer conn.Close()
	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	conn.SetReadLimit(16 << 10)
	conn.SetReadDeadline(time.Now().Add(75 * time.Second))
	conn.SetPongHandler(func(string) error { return conn.SetReadDeadline(time.Now().Add(75 * time.Second)) })
	var writeMu sync.Mutex
	write := func(response sessionResponse) {
		writeMu.Lock()
		defer writeMu.Unlock()
		conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
		if conn.WriteJSON(response) != nil {
			cancel()
			conn.Close()
		}
	}
	go func() {
		ticker := time.NewTicker(25 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				if conn.WriteControl(websocket.PingMessage, nil, time.Now().Add(10*time.Second)) != nil {
					cancel()
					conn.Close()
					return
				}
			}
		}
	}()
	slots := make(chan struct{}, 4)
	for {
		var message sessionRequest
		if conn.ReadJSON(&message) != nil {
			return
		}
		if message.ID == "" || len(message.ID) > 128 {
			return
		}
		if !sessionReads[message.Path] {
			write(sessionResponse{message.ID, 400, json.RawMessage(`{"error":"Unsupported session read"}`)})
			continue
		}
		select {
		case slots <- struct{}{}:
		case <-ctx.Done():
			return
		}
		go func(message sessionRequest) {
			defer func() { <-slots }()
			requestContext, stop := context.WithTimeout(ctx, 60*time.Second)
			defer stop()
			query := url.Values{}
			for key, value := range message.Query {
				query.Set(key, value)
			}
			request := r.Clone(requestContext)
			request.Method = http.MethodGet
			request.URL = &url.URL{Path: message.Path, RawQuery: query.Encode()}
			request.RequestURI = request.URL.RequestURI()
			request.Header = r.Header.Clone()
			request.Header.Del("Upgrade")
			request.Header.Del("Connection")
			output := &sessionWriter{header: make(http.Header)}
			handler.ServeHTTP(output, request)
			body := output.Bytes()
			if output.overflow || !json.Valid(body) {
				output.status = 500
				body = []byte(`{"error":"Invalid or oversized session response"}`)
			}
			if output.overflow {
				output.status = http.StatusRequestEntityTooLarge
			}
			if output.status == 0 {
				output.status = 200
			}
			write(sessionResponse{message.ID, output.status, body})
		}(message)
	}
}
