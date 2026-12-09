package service

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"os"
	"sync"
	"sync/atomic"
	"time"
)

type Service struct {
	cast                castStore
	workInit            sync.Once
	work                *workerEvents
	protectionLocalTest func(*protectionSyncCommand) (protectionSyncSnapshot, error)
	protectionSyncMu    sync.Mutex
	piBulk              sync.Mutex
	piRate              sync.Mutex
	mediaWorker         bool
	archiveEpoch        atomic.Uint64
	archiveStatusMu     sync.Mutex
	archiveActive       map[string]*archiveActivity
	archiveMemory       archiveMemoryGuard
	archiveTrusted      bool                 // private maintenance instance; never used by HTTP handlers
	datasetDiskCheck    func(*os.File) error // injected only for synthetic filesystem capacity tests
	fsMu                sync.Mutex           // serialize API mutation publication and revision checks
	vaultGate           sync.RWMutex         // filesystem operations must finish before an unmount
	vaults              *vaultManager
	config              Config
	db                  *sql.DB
	mu                  sync.Mutex
	driveMu             sync.Mutex
	copyCancels         map[string]context.CancelFunc // guarded by mu
}

func ID() string {
	b := make([]byte, 16)
	if _, e := rand.Read(b); e != nil {
		panic(e)
	}
	return hex.EncodeToString(b)
}
func New(c Config) (*Service, error) {
	var d *sql.DB
	var e error
	if c.SQLite != "" {
		d, e = openSQLite(c.SQLite)
	} else {
		d, e = openDB(c.DSN)
	}
	if e != nil {
		return nil, e
	}
	if e = os.MkdirAll(c.State, 0700); e != nil {
		d.Close()
		return nil, e
	}
	v, e := newVaultManager(c)
	if e != nil {
		d.Close()
		return nil, e
	}
	return &Service{config: c, db: d, vaults: v}, nil
}
func (s *Service) Close() {
	s.cast.close()
	s.events().running.Store(false)
	if s.vaults != nil {
		s.vaults.close()
	}
	s.db.Close()
}
func (s *Service) Migrate() error {
	return migrateSchema(s.db, s.config.SQLite != "")
}

func migrateSchema(db *sql.DB, sqlite bool) error {
	if sqlite {
		_, err := db.Exec(sqliteSchema)
		return err
	}
	// Execute separately: MySQL connections do not enable multiStatements.
	for _, schema := range []string{operationsSchema, hostingAccessSchema} {
		if _, err := db.Exec(schema); err != nil {
			return err
		}
	}
	return nil
}

// Explicit schema maintenance does not start a broker or any filesystem worker.
// This permits initializing a new HA app before importing its sealed registry.
func MigrateConfig(c Config) error {
	var d *sql.DB
	var e error
	if c.SQLite != "" {
		d, e = openSQLite(c.SQLite)
	} else {
		d, e = openDB(c.DSN)
	}
	if e != nil {
		return e
	}
	defer d.Close()
	return migrateSchema(d, c.SQLite != "")
}
func (s *Service) Run(ctx context.Context) {
	s.events().running.Store(true)
	watchCtx, stopWatch := context.WithCancel(ctx)
	watchDone := make(chan struct{})
	go func() { defer close(watchDone); s.watchWorkerSources(watchCtx) }()
	defer func() { stopWatch(); <-watchDone }()
	go s.protectionSyncLoop(ctx)
	if s.config.SQLite != "" {
		s.runSQLite(ctx)
		return
	}
	// A database advisory lock prevents two workers publishing the same job.
	for ctx.Err() == nil {
		conn, e := s.db.Conn(ctx)
		if e != nil {
			wait(ctx, 5*time.Second)
			continue
		}
		var got int
		e = conn.QueryRowContext(ctx, "SELECT GET_LOCK('filebeans-companion-worker',0)").Scan(&got)
		if e != nil || got != 1 {
			conn.Close()
			wait(ctx, 5*time.Second)
			continue
		}
		s.loop(ctx, conn)
		conn.ExecContext(context.Background(), "SELECT RELEASE_LOCK('filebeans-companion-worker')")
		conn.Close()
		wait(ctx, 5*time.Second)
	}
}
func (s *Service) loop(ctx context.Context, lease *sql.Conn) {
	workerCtx, cancel := context.WithCancel(ctx)
	defer cancel()
	if lease != nil {
		workerCtx = context.WithValue(workerCtx, workerLeaseKey{}, &workerLease{conn: lease, cancel: cancel, changed: make(chan struct{}, 1)})
	}
	heartbeatDone := make(chan struct{})
	go func() {
		defer close(heartbeatDone)
		if w, ok := workerCtx.Value(workerLeaseKey{}).(*workerLease); ok {
			w.monitor(workerCtx)
		}
	}()
	defer func() { cancel(); <-heartbeatDone }()
	ctx = workerCtx
	archiveDone := make(chan struct{})
	go func() { defer close(archiveDone); s.runPiOptional(ctx, s.archiveSyncLoop) }()
	defer func() { cancel(); <-archiveDone }()
	thumbnailDone := make(chan struct{})
	go func() { defer close(thumbnailDone); s.runPiOptional(ctx, s.thumbnailBackfill) }()
	defer func() { cancel(); <-thumbnailDone }()
	datasetDone := make(chan struct{})
	go func() {
		defer close(datasetDone)
		if s.config.Profile != "pi" {
			s.runWorker(ctx, workDataset, func(ctx context.Context) time.Time {
				if s.datasetWorker(ctx) {
					return time.Now()
				}
				return s.jobDeadline("dataset")
			})
		}
	}()
	defer func() { cancel(); <-datasetDone }()
	editDone := make(chan struct{})
	go func() {
		defer close(editDone)
		s.runWorker(ctx, workEdit, func(ctx context.Context) time.Time {
			if s.mediaEditWorker(ctx) {
				return time.Now()
			}
			return s.jobDeadline(mediaEditKind)
		})
	}()
	defer func() { cancel(); <-editDone }()
	maintenanceDone := make(chan struct{})
	go func() { defer close(maintenanceDone); s.maintenance(ctx) }()
	defer func() { cancel(); <-maintenanceDone }()
	s.runWorker(ctx, workCopy, func(ctx context.Context) time.Time {
		s.mu.Lock()
		data, e := s.operationRecords("copy", true)
		var selected *Job
		if e == nil {
			for i := len(data) - 1; i >= 0; i-- {
				var j Job
				if json.Unmarshal(data[i], &j) != nil {
					continue
				}
				if j.State == "queued" || j.State == "preparing" || j.State == "running" || j.State == "discovering" || j.State == "waiting" {
					if j.Next <= time.Now().Unix() {
						selected = &j
						break
					}
				}
			}
		}
		s.mu.Unlock()
		if selected != nil {
			if s.piWait(ctx) != nil {
				return time.Time{}
			}
			s.runJob(ctx, selected)
			return time.Now()
		}
		if e != nil {
			return time.Now().Add(5 * time.Second)
		}
		return s.jobDeadline("copy")
	})
}

// Maintenance is independent of the serial copy worker, including long transfers.
func (s *Service) maintenance(ctx context.Context) {
	s.runWorker(ctx, workMaintenance, func(ctx context.Context) time.Time {
		s.vaultGate.RLock()
		s.mu.Lock()
		for _, root := range s.config.Roots {
			if r, e := s.root(root.Name); e == nil {
				_ = mkdir(r, "Trash")
				_ = accessibleDirectory(r, "Trash")
				r.Close()
			}
		}
		s.cleanupExpiredNativeGoogle()
		s.reconcileTrash()
		if s.vaults != nil && s.vaults.remote != nil {
			for _, v := range s.vaults.status() {
				if v.Trashed > 0 && v.Trashed+10*24*3600 <= time.Now().Unix() && s.guardArchiveVaultWrite(v.ID) == nil {
					_ = s.vaults.remote.folderAction(v.ID, "purge", "")
				}
			}
		}
		s.mu.Unlock()
		s.vaultGate.RUnlock()
		return s.maintenanceDeadline()
	})
}

func wait(ctx context.Context, d time.Duration) {
	select {
	case <-ctx.Done():
	case <-time.After(d):
	}
}
