package service

import (
	"bytes"
	"context"
	"crypto/subtle"
	"embed"
	"errors"
	"image/jpeg"
	"io"
	"mime"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// No persisted grants, disk renditions, background scans or maintenance loops.
// Restarting the server invalidates all grants and releases every rendition.
const castSessionLimit = 16
const castImageLimit = 2 * 1024 * 1024
const castLifetime = 24 * time.Hour

//go:embed castreceiver/index.html castreceiver/receiver.mjs castreceiver/icon.png
var castReceiver embed.FS

type castStore struct {
	mu            sync.Mutex
	uploadMu      sync.Mutex
	sessions      map[string]*castGrant
	retainedBytes int
}
type castGrant struct {
	id, token                       string
	item                            Item
	revision, identity, contentType string
	image                           []byte
	protected                       bool
	expires                         time.Time
	timer                           *time.Timer
	readers                         int
	revoked                         bool
	cancelled                       chan struct{}
}
type castRequest struct {
	Source   string `json:"source"`
	Path     string `json:"path"`
	Revision string `json:"revision"`
}
type castResponse struct {
	ID           string `json:"id"`
	MediaPath    string `json:"mediaPath"`
	RevokePath   string `json:"revokePath"`
	ContentType  string `json:"contentType"`
	Expires      int64  `json:"expires"`
	ActivityPath string `json:"activityPath,omitempty"`
}

func (g *castGrant) response() castResponse {
	out := castResponse{ID: g.id, MediaPath: "/cast/media/" + g.id + "/" + g.token,
		RevokePath: "/cast/session/" + g.id + "/" + g.token, ContentType: g.contentType, Expires: g.expires.Unix()}
	if g.protected {
		out.ActivityPath = out.RevokePath + "/activity"
	}
	return out
}
func (c *castStore) removeLocked(id string) {
	if g := c.sessions[id]; g != nil {
		g.timer.Stop()
		close(g.cancelled)
		g.revoked = true
		if g.readers == 0 {
			c.retainedBytes -= len(g.image)
			g.image = nil
		}
		delete(c.sessions, id)
	}
}
func (c *castStore) close() {
	c.mu.Lock()
	defer c.mu.Unlock()
	for id := range c.sessions {
		c.removeLocked(id)
	}
}
func (s *Service) castRoutes(auth, public *http.ServeMux) {
	auth.HandleFunc("POST /v1/cast/sessions", s.createCast)
	auth.HandleFunc("DELETE /v1/cast/sessions/{id}", func(w http.ResponseWriter, r *http.Request) {
		s.cast.mu.Lock()
		s.cast.removeLocked(r.PathValue("id"))
		s.cast.mu.Unlock()
		w.WriteHeader(204)
	})
	public.HandleFunc("GET /cast/receiver/{asset}", func(w http.ResponseWriter, r *http.Request) {
		asset := r.PathValue("asset")
		if asset != "index.html" && asset != "receiver.mjs" && asset != "icon.png" {
			http.NotFound(w, r)
			return
		}
		b, err := castReceiver.ReadFile("castreceiver/" + asset)
		if err != nil {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", mime.TypeByExtension(filepath.Ext(asset)))
		w.Header().Set("Referrer-Policy", "no-referrer")
		// CAF loads Shaka from Google and uses the receiver's local IPC WebSocket.
		w.Header().Set("Content-Security-Policy", "default-src 'self' https://www.gstatic.com https://*.google.com; script-src 'self' https://www.gstatic.com https://ajax.googleapis.com; connect-src 'self' https://*.google.com https://*.googleapis.com ws://localhost:8008/v2/ipc; img-src 'self'; media-src 'self' blob:; style-src 'unsafe-inline'; object-src 'none'; frame-ancestors 'none'")
		w.Write(b)
	})
	public.HandleFunc("OPTIONS /cast/media/{id}/{token}", func(w http.ResponseWriter, r *http.Request) { castCORS(w); w.WriteHeader(204) })
	public.HandleFunc("GET /cast/media/{id}/{token}", s.serveCast)
	public.HandleFunc("POST /cast/session/{id}/{token}/activity", s.castActivity)
	public.HandleFunc("OPTIONS /cast/session/{id}/{token}/activity", func(w http.ResponseWriter, r *http.Request) { castCORS(w); w.WriteHeader(204) })
	public.HandleFunc("OPTIONS /cast/session/{id}/{token}", func(w http.ResponseWriter, r *http.Request) { castCORS(w); w.WriteHeader(204) })
	public.HandleFunc("DELETE /cast/session/{id}/{token}", func(w http.ResponseWriter, r *http.Request) {
		castCORS(w)
		s.cast.mu.Lock()
		defer s.cast.mu.Unlock()
		if g := s.cast.findLocked(r); g != nil {
			s.cast.removeLocked(g.id)
		}
		w.WriteHeader(204)
	})
}
func castCORS(w http.ResponseWriter) {
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, HEAD, POST, DELETE, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "Range, Content-Type")
	w.Header().Set("Access-Control-Expose-Headers", "Content-Length, Content-Range, Accept-Ranges")
	w.Header().Set("Referrer-Policy", "no-referrer")
	w.Header().Set("X-Robots-Tag", "noindex, nofollow, noarchive")
}
func (c *castStore) findLocked(r *http.Request) *castGrant {
	g := c.sessions[r.PathValue("id")]
	if g == nil || !time.Now().Before(g.expires) || subtle.ConstantTimeCompare([]byte(g.token), []byte(r.PathValue("token"))) != 1 {
		return nil
	}
	return g
}

// Keep the read lease request-scoped, exactly as filesystemContent does.
func (s *Service) castRoot(item Item) (rootFS, string, bool, error) {
	p, err := filesystemPath(item.Path)
	if err != nil || p == "." || protected(p) {
		return nil, "", false, ErrUnsafe
	}
	known := false
	for _, configured := range s.config.Roots {
		if configured.Name == item.Source {
			known = true
			break
		}
	}
	if !known {
		return nil, "", false, ErrUnsafe
	}
	root, err := s.root(item.Source)
	if err != nil {
		return nil, "", false, err
	}
	if err = safe(root, p); err != nil {
		root.Close()
		return nil, "", false, err
	}
	private := false
	if guarded, ok := root.(*guardedRoot); ok && guarded.lease != nil {
		boundary, _, e := guarded.lease.Boundary(filepath.Join(root.Name(), p))
		if e != nil {
			root.Close()
			return nil, "", false, protectionError(e)
		}
		private = boundary != nil
	} else {
		for _, v := range s.config.Vaults {
			boundary := v.Path
			if boundary == "" {
				boundary = "/"
			}
			if v.Source == item.Source && within("/"+p, boundary) {
				private = true
			}
		}
		if s.vaults != nil && s.vaults.pathVault(item.Source, p) != nil {
			private = true
		}
		if private && s.vaults == nil {
			root.Close()
			return nil, "", false, ErrVaultLocked
		}
	}
	return root, p, private, nil
}

func (s *Service) castActivity(w http.ResponseWriter, r *http.Request) {
	castCORS(w)
	s.cast.mu.Lock()
	g := s.cast.findLocked(r)
	s.cast.mu.Unlock()
	if g == nil || !g.protected {
		http.NotFound(w, r)
		return
	}
	root, p, private, err := s.castRoot(g.item)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	defer root.Close()
	if !private {
		http.NotFound(w, r)
		return
	}
	f, err := filesystemOpenFile(root, p)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil || filesystemRevision(st) != g.revision || moveIdentity(st) != g.identity {
		http.NotFound(w, r)
		return
	}
	select {
	case <-g.cancelled:
		http.NotFound(w, r)
		return
	default:
	}
	if err = s.datasetActivity(g.item); err != nil {
		http.NotFound(w, r)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) createCast(w http.ResponseWriter, r *http.Request) {
	if !s.config.Filesystem.Enabled {
		http.NotFound(w, r)
		return
	}
	var req castRequest
	imageUpload := r.URL.Query().Get("image") == "true"
	if imageUpload {
		req = castRequest{Source: r.URL.Query().Get("source"), Path: r.URL.Query().Get("path"), Revision: r.URL.Query().Get("revision")}
	} else if err := body(r, &req); err != nil {
		fail(w, err)
		return
	}
	if req.Source == "drive" || req.Revision == "" {
		fail(w, ErrUnsafe)
		return
	}
	// Use the same guarded read access as native protected-file playback.
	root, p, isProtected, err := s.castRoot(Item{Source: req.Source, Path: req.Path})
	if err != nil {
		fail(w, err)
		return
	}
	defer root.Close()
	f, err := filesystemOpenFile(root, p)
	if err != nil {
		fail(w, err)
		return
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil {
		fail(w, err)
		return
	}
	if !st.Mode().IsRegular() || filesystemRevision(st) != req.Revision {
		fail(w, ErrConflict)
		return
	}
	contentType := mime.TypeByExtension(strings.ToLower(filepath.Ext(st.Name())))
	if contentType == "" {
		contentType = filesystemInfo(p, st).Type
	}
	if !strings.HasPrefix(contentType, "audio/") && !strings.HasPrefix(contentType, "video/") && !strings.HasPrefix(contentType, "image/") {
		fail(w, ErrUnsafe)
		return
	}
	if imageUpload != strings.HasPrefix(contentType, "image/") {
		fail(w, ErrUnsafe)
		return
	}
	// Serialize decoding without blocking revocation or existing playback.
	s.cast.uploadMu.Lock()
	defer s.cast.uploadMu.Unlock()
	s.cast.mu.Lock()
	full := len(s.cast.sessions) >= castSessionLimit
	s.cast.mu.Unlock()
	if full {
		reply(w, 429, map[string]string{"error": "Casting session limit reached"})
		return
	}
	var image []byte
	if imageUpload {
		_ = http.NewResponseController(w).SetReadDeadline(time.Now().Add(15 * time.Second))
		image, err = io.ReadAll(http.MaxBytesReader(w, r.Body, castImageLimit))
		if err != nil {
			reply(w, 413, map[string]string{"error": "Image too large"})
			return
		}
		size, err := jpeg.DecodeConfig(bytes.NewReader(image))
		if err != nil || size.Width < 1 || size.Height < 1 || size.Width > 1280 || size.Height > 720 {
			fail(w, ErrUnsafe)
			return
		}
		// Validate complete JPEG data; DecodeConfig alone accepts truncated uploads.
		if _, err = jpeg.Decode(bytes.NewReader(image)); err != nil {
			fail(w, ErrUnsafe)
			return
		}
		contentType = "image/jpeg"
	}
	s.cast.mu.Lock()
	defer s.cast.mu.Unlock()
	if s.cast.sessions == nil {
		s.cast.sessions = make(map[string]*castGrant)
	}
	g := &castGrant{id: ID(), token: ID(), item: Item{Source: req.Source, Path: "/" + p}, revision: req.Revision, identity: moveIdentity(st), contentType: contentType, image: image, protected: isProtected, expires: time.Now().Add(castLifetime), cancelled: make(chan struct{})}
	g.timer = time.AfterFunc(castLifetime, func() { s.cast.mu.Lock(); defer s.cast.mu.Unlock(); s.cast.removeLocked(g.id) })
	if s.cast.retainedBytes+len(image) > castSessionLimit*castImageLimit {
		g.timer.Stop()
		reply(w, 429, map[string]string{"error": "Casting memory limit reached"})
		return
	}
	s.cast.retainedBytes += len(image)
	s.cast.sessions[g.id] = g
	reply(w, 201, g.response())
}
func (s *Service) serveCast(w http.ResponseWriter, r *http.Request) {
	castCORS(w)
	s.cast.mu.Lock()
	g := s.cast.findLocked(r)
	if g != nil {
		g.readers++
	}
	s.cast.mu.Unlock()
	if g == nil {
		http.NotFound(w, r)
		return
	}
	defer func() {
		s.cast.mu.Lock()
		defer s.cast.mu.Unlock()
		g.readers--
		if g.readers == 0 && g.revoked {
			s.cast.retainedBytes -= len(g.image)
			g.image = nil
		}
	}()
	root, p, isProtected, err := s.castRoot(g.item)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	defer root.Close()
	if isProtected != g.protected {
		http.NotFound(w, r)
		return
	}
	f, err := filesystemOpenFile(root, p)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil || filesystemRevision(st) != g.revision || moveIdentity(st) != g.identity {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", g.contentType)
	_ = http.NewResponseController(w).SetWriteDeadline(time.Now().Add(time.Minute))
	guarded := castWriter{ResponseWriter: w, ctx: r.Context(), cancelled: g.cancelled, expires: g.expires}
	if g.image != nil {
		http.ServeContent(guarded, r, "image.jpg", time.Time{}, bytes.NewReader(g.image))
	} else {
		http.ServeContent(guarded, r, "media", st.ModTime(), f)
	}
}

// Prevent a revoked request from continuing through buffered copies/sendfile.
type castWriter struct {
	http.ResponseWriter
	ctx       context.Context
	cancelled <-chan struct{}
	expires   time.Time
}

func (w castWriter) Write(p []byte) (int, error) {
	select {
	case <-w.cancelled:
		return 0, errors.New("casting ended")
	case <-w.ctx.Done():
		return 0, w.ctx.Err()
	default:
	}
	if !time.Now().Before(w.expires) {
		return 0, os.ErrPermission
	}
	return w.ResponseWriter.Write(p)
}
