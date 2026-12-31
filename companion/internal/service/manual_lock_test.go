package service

import (
	"bytes"
	"context"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"golang.org/x/sys/unix"
)

func TestExplicitGroupLockSkipsStatusActivityAndSynchronizationWaits(t *testing.T) {
	one, _, _, _ := protectionPair(t)
	original := one.protectionLocalTest
	one.protectionLocalTest = func(cmd *protectionSyncCommand) (protectionSyncSnapshot, error) {
		if cmd == nil || cmd.Action != "lock" {
			t.Error("explicit lock made a preliminary status/activity request")
		}
		return original(cmd)
	}
	one.protectionSyncMu.Lock()
	defer one.protectionSyncMu.Unlock()
	one.vaultGate.RLock()
	defer one.vaultGate.RUnlock()
	out := make(chan *httptest.ResponseRecorder, 1)
	go func() {
		r := httptest.NewRequest("POST", "/v1/protection/lock", nil)
		r.Header.Set("Authorization", "Bearer "+one.config.Token)
		w := httptest.NewRecorder()
		one.Handler().ServeHTTP(w, r)
		out <- w
	}()
	select {
	case w := <-out:
		if w.Code != 200 || !strings.Contains(w.Body.String(), `"groupState":"locked"`) {
			t.Fatal(w.Code, w.Body.String())
		}
	case <-time.After(2 * time.Second):
		t.Fatal("explicit lock waited for background synchronization or an ordinary request")
	}
}

func TestLegacyExplicitLockDoesNotCancelWorkersOrWaitForRequests(t *testing.T) {
	stopped := false
	s := &Service{config: Config{Token: strings.Repeat("t", 32)}, vaults: &vaultManager{
		states: []*vaultState{{config: VaultConfig{ID: "private", Source: "disk", Mount: t.TempDir()}, unlocked: true}},
	}, copyCancels: map[string]context.CancelFunc{"ordinary": func() { stopped = true }}}
	s.vaultGate.RLock()
	defer s.vaultGate.RUnlock()
	r := httptest.NewRequest("POST", "/v1/vaults/private/lock", nil)
	r.Header.Set("Authorization", "Bearer "+s.config.Token)
	w := httptest.NewRecorder()
	s.Handler().ServeHTTP(w, r)
	if w.Code != 200 || stopped || s.vaults.states[0].unlocked {
		t.Fatal("legacy lock waited, cancelled work, or left access open", w.Code, stopped)
	}
}

func TestExplicitLockWithOpenProtectedFiles(t *testing.T) {
	if os.Getenv("FILEBEANS_TEST_FUSE") != "1" {
		t.Skip("isolated FUSE runtime required")
	}
	b := testBroker(t)
	b.config.Gocryptfs = os.Getenv("FILEBEANS_TEST_GOCRYPTFS")
	b.config.Fusermount = "/test-tools/fusermount3"
	b.manager.memoryCheck = func() error { return nil }
	key := bytes.Repeat([]byte{0x42}, 32)
	var held []*os.File
	var entries []brokerEntry
	current := func(id string) brokerEntry {
		for _, entry := range b.registry.Entries {
			if entry.ID == id {
				return entry
			}
		}
		t.Fatal("entry missing")
		return brokerEntry{}
	}
	for _, name := range []string{"PrivateOne", "PrivateTwo"} {
		entry, err := b.reserve("disk", "/", name, "synthetic-immediate-"+name)
		if err != nil {
			t.Fatal(err)
		}
		if err = b.open(entry, key); err != nil {
			t.Fatal(err)
		}
		entry = current(entry.ID)
		path := filepath.Join(b.publicPath(entry), "held-file")
		if err = os.WriteFile(path, []byte("synthetic protected contents"), 0660); err != nil {
			t.Fatal(err)
		}
		file, err := os.OpenFile(path, os.O_RDWR, 0)
		if err != nil {
			t.Fatal(err)
		}
		defer file.Close()
		if _, err = file.ReadAt(make([]byte, 8), 0); err != nil {
			t.Fatal(err)
		}
		held = append(held, file)
		entries = append(entries, entry)
	}
	ordinaryPath := filepath.Join(b.config.Roots[0].Path, "ordinary")
	if err := os.WriteFile(ordinaryPath, []byte("ordinary"), 0660); err != nil {
		t.Fatal(err)
	}
	ordinary, err := os.Open(ordinaryPath)
	if err != nil {
		t.Fatal(err)
	}
	defer ordinary.Close()
	gate, err := os.Open(filepath.Join(b.config.Runtime, "gate"))
	if err != nil {
		t.Fatal(err)
	}
	defer gate.Close()
	if err = unix.Flock(int(gate.Fd()), unix.LOCK_SH); err != nil {
		t.Fatal(err)
	}
	result := make(chan *httptest.ResponseRecorder, 1)
	go func() { result <- brokerRequest(b, &b.config.ControlUID, "POST", "/v1/protection/lock", "") }()
	select {
	case w := <-result:
		if w.Code != 200 {
			t.Fatal(w.Code, w.Body.String())
		}
	case <-time.After(2 * time.Second):
		gate.Close()
		t.Fatal("lock waited for held file descriptors or a reader lease")
	}
	for _, entry := range entries {
		if vaultMounted(b.manager.find(entry.ID).config) {
			t.Fatal("protected filesystem remains mounted after lock")
		}
	}
	if _, err = ordinary.ReadAt(make([]byte, 8), 0); err != nil {
		t.Fatal("locking affected an ordinary file", err)
	}
	if len(b.manager.metadataKey) != 0 || b.protectionStatus().State != "locked" {
		t.Fatal("explicit lock retained open access")
	}
	// Old handles remain open while a fresh explicit unlock creates new mounts.
	gate.Close()
	for _, entry := range entries {
		if err = b.open(entry, key); err != nil {
			t.Fatal("unlock after immediate lock", err)
		}
		entry = current(entry.ID)
		if data, err := os.ReadFile(filepath.Join(b.publicPath(entry), "held-file")); err != nil || string(data) != "synthetic protected contents" {
			t.Fatal("reopened protected file differs", err)
		}
	}
}
