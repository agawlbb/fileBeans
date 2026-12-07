package service

import (
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"

	"golang.org/x/sys/unix"
)

// Cleanup sleeps until an existing retention/grant deadline, or an actual
// journal/protection change. With no retained work it does not open the DB.
func (s *Service) maintenanceDeadline() time.Time {
	rows, err := s.records("trash")
	if err != nil {
		return time.Now().Add(time.Minute)
	}
	var due time.Time
	deadline := func(seconds int64) {
		next := time.Unix(seconds, 0)
		if !next.After(time.Now()) {
			next = time.Now().Add(time.Minute)
		}
		due = sooner(due, next)
	}
	for _, raw := range rows {
		var t Trash
		if json.Unmarshal(raw, &t) != nil {
			continue
		}
		switch t.State {
		case "retained":
			if !t.EditPending {
				deadline(t.Expires)
			}
		case "trashing", "restoring", "purging":
			deadline(0)
		}
	}
	if s.vaults != nil && s.vaults.remote != nil {
		for _, v := range s.vaults.status() {
			if v.Trashed > 0 {
				deadline(v.Trashed + 10*24*3600)
			}
		}
	}
	dir, err := s.nativeCredentialDirectory()
	if err != nil {
		return due
	}
	entries, err := os.ReadDir(dir)
	if err != nil || len(entries) > 256 {
		return due
	}
	for _, entry := range entries {
		if entry.IsDir() || !strings.HasSuffix(entry.Name(), ".json") {
			continue
		}
		if _, err := nativeCredentialID("native:" + strings.TrimSuffix(entry.Name(), ".json")); err != nil {
			continue
		}
		fd, err := unix.Open(filepath.Join(dir, entry.Name()), unix.O_RDONLY|unix.O_NOFOLLOW|unix.O_CLOEXEC, 0)
		if err != nil {
			continue
		}
		f := os.NewFile(uintptr(fd), entry.Name())
		raw, err := io.ReadAll(io.LimitReader(f, 32769))
		f.Close()
		var credential nativeDriveCredential
		if err == nil && len(raw) <= 32768 && json.Unmarshal(raw, &credential) == nil {
			deadline(credential.Deadline + 1)
		}
	}
	return due
}
