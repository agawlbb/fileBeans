package service

import (
	"crypto/rand"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"syscall"

	"golang.org/x/sys/unix"
)

// These are the public forward-mode format settings of gocryptfs 2.6.1.
// Explicit -masterkey=stdin mounts do not need a password-wrapped key. Create
// only public metadata, without ever giving initialization the master key.
func initializeVaultCipher(directory string) error {
	return initializeVaultCipherPinned(directory, nil)
}

func initializeVaultCipherPinned(directory string, pinned *os.File) error {
	if pinned != nil {
		directory = brokerFD(pinned)
	}
	entries, err := os.ReadDir(directory)
	if err != nil {
		return err
	}
	resumeIV := len(entries) == 1 && entries[0].Name() == "gocryptfs.diriv" && entries[0].Type().IsRegular()
	if len(entries) != 0 && !resumeIV {
		return ErrConflict
	}
	salt := make([]byte, 32)
	dirIV := make([]byte, 16)
	if _, err = rand.Read(salt); err != nil {
		return err
	}
	if _, err = rand.Read(dirIV); err != nil {
		return err
	}
	config := map[string]any{
		"Creator":      "fileBeans masterkey-only",
		"Version":      2,
		"FeatureFlags": []string{"HKDF", "GCMIV128", "DirIV", "EMENames", "LongNames", "Raw64"},
		// Public compatibility parameters required by gocryptfs -info. There is
		// no EncryptedKey, configuration password, or password unlock path.
		"ScryptObject": map[string]any{"Salt": salt, "N": 65536, "R": 8, "P": 1, "KeyLen": 32},
	}
	ivPath := filepath.Join(directory, "gocryptfs.diriv")
	if resumeIV {
		info, statErr := entries[0].Info()
		if statErr != nil || info.Size() != 16 {
			return ErrUnsafe
		}
	} else {
		f, openErr := os.OpenFile(ivPath, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0400)
		if openErr != nil {
			return openErr
		}
		_, err = f.Write(dirIV)
		if err == nil {
			err = f.Sync()
		}
		closeErr := f.Close()
		if err == nil {
			err = closeErr
		}
	}
	if err == nil {
		err = brokerAtomicJSON(filepath.Join(directory, "gocryptfs.conf"), config, 0400, -1)
	}
	if err != nil && !resumeIV {
		// Only our new, public diriv exists; leave an empty directory for retry.
		// A published config is a complete filesystem even if directory fsync failed.
		if _, confErr := os.Stat(filepath.Join(directory, "gocryptfs.conf")); os.IsNotExist(confErr) {
			_ = os.Remove(ivPath)
		}
	}
	return err
}

// Imported/legacy configs may contain a wrapped key. Remove that field before
// mounting, retaining all public format settings and the original ownership.
func removeVaultWrappedKey(v VaultConfig) error {
	path := filepath.Join(vaultCipherDirectory(v), "gocryptfs.conf")
	fd, err := unix.Open(path, unix.O_RDONLY|unix.O_NOFOLLOW|unix.O_CLOEXEC, 0)
	if err != nil {
		return err
	}
	f := os.NewFile(uintptr(fd), path)
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return err
	}
	owner := info.Sys().(*syscall.Stat_t)
	if !info.Mode().IsRegular() || info.Size() > 1<<20 || owner.Nlink != 1 {
		return ErrUnsafe
	}
	data, err := io.ReadAll(io.LimitReader(f, 1<<20+1))
	if err != nil {
		return err
	}
	defer clear(data)
	var config map[string]json.RawMessage
	if err = json.Unmarshal(data, &config); err != nil || config == nil {
		return ErrUnsafe
	}
	changed := false
	for name := range config {
		if strings.EqualFold(name, "EncryptedKey") {
			clear(config[name])
			delete(config, name)
			changed = true
		}
	}
	if !changed {
		return nil
	}
	temp, err := os.CreateTemp(filepath.Dir(path), ".keyless-config-")
	if err != nil {
		return err
	}
	defer os.Remove(temp.Name())
	defer temp.Close()
	if err = temp.Chown(int(owner.Uid), int(owner.Gid)); err != nil {
		return err
	}
	if err = temp.Chmod(info.Mode().Perm()); err != nil {
		return err
	}
	if err = json.NewEncoder(temp).Encode(config); err != nil {
		return err
	}
	if err = temp.Sync(); err != nil {
		return err
	}
	if err = temp.Close(); err != nil {
		return err
	}
	if err = os.Rename(temp.Name(), path); err != nil {
		return err
	}
	dir, err := os.Open(filepath.Dir(path))
	if err != nil {
		return err
	}
	defer dir.Close()
	return dir.Sync()
}
