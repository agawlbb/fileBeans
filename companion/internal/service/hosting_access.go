package service

import (
	"context"
	"log"
	"net"
	"net/http"
	"strings"
	"time"
)

// Unwrap keeps ResponseController deadlines working through the access recorder.
type hostingAccessWriter struct {
	http.ResponseWriter
	status int
	bytes  int64
}

func (w *hostingAccessWriter) Unwrap() http.ResponseWriter { return w.ResponseWriter }

func (w *hostingAccessWriter) WriteHeader(status int) {
	if w.status == 0 && (status >= 200 || status == http.StatusSwitchingProtocols) {
		w.status = status
	}
	w.ResponseWriter.WriteHeader(status)
}

func (w *hostingAccessWriter) Write(data []byte) (int, error) {
	if w.status == 0 {
		w.status = http.StatusOK
	}
	n, err := w.ResponseWriter.Write(data)
	w.bytes += int64(n)
	return n, err
}

func hostingLogValue(value string, limit int) string {
	// Bound attacker-controlled fields and keep them valid for SQL text columns.
	value = strings.ToValidUTF8(value, "\uFFFD")
	if len(value) > limit {
		value = value[:limit]
		value = strings.ToValidUTF8(value, "")
	}
	return value
}

func (s *Service) hostingAccessHandler(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		started := time.Now()
		recorder := &hostingAccessWriter{ResponseWriter: w}
		returned := false
		defer func() {
			status := recorder.status
			if status == 0 {
				status = http.StatusOK
				if !returned {
					status = http.StatusInternalServerError
				}
			}
			id, _, _ := strings.Cut(strings.TrimPrefix(r.URL.Path, "/h/"), "/")
			if !hostingID(id) {
				id = ""
			}
			remote := r.RemoteAddr
			if host, _, err := net.SplitHostPort(remote); err == nil {
				remote = host
			}
			// A disconnected client must not cancel the database insert. Bound the
			// write, report failures, and preserve the original download response.
			ctx, cancel := context.WithTimeout(context.WithoutCancel(r.Context()), 5*time.Second)
			defer cancel()
			_, err := s.db.ExecContext(ctx, `INSERT INTO fb_hosting_access
				(id,hosting_id,requested_at,method,remote_addr,forwarded_for,user_agent,status_code,bytes_sent,duration_ms)
				VALUES (?,?,?,?,?,?,?,?,?,?)`, ID(), id, started.UnixMicro(), hostingLogValue(r.Method, 32),
				hostingLogValue(remote, 64), hostingLogValue(r.Header.Get("X-Forwarded-For"), 1024),
				hostingLogValue(r.UserAgent(), 1024), status, recorder.bytes, time.Since(started).Milliseconds())
			if err != nil {
				// Never include file paths, request headers or database credentials.
				log.Print("Public hosting access database write failed")
			}
		}()
		next.ServeHTTP(recorder, r)
		returned = true
	})
}
