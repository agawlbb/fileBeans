package service

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"testing"
)

func TestVaultInitializationHasNoKeyInput(t *testing.T) {
	directory := t.TempDir()
	if err := initializeVaultCipher(directory); err != nil {
		t.Fatal(err)
	}
	config, err := os.ReadFile(filepath.Join(directory, "gocryptfs.conf"))
	if err != nil || bytes.Contains(config, []byte("EncryptedKey")) {
		t.Fatal("key material in config", err)
	}
	iv, err := os.ReadFile(filepath.Join(directory, "gocryptfs.diriv"))
	if err != nil || len(iv) != 16 {
		t.Fatal("invalid public directory IV", err)
	}
	if err := initializeVaultCipher(directory); err != ErrConflict {
		t.Fatal("existing filesystem overwritten", err)
	}
	after, _ := os.ReadFile(filepath.Join(directory, "gocryptfs.diriv"))
	if !bytes.Equal(iv, after) {
		t.Fatal("existing directory IV changed")
	}
	// A crash between diriv and config publication must retry without replacing IV.
	if err := os.Remove(filepath.Join(directory, "gocryptfs.conf")); err != nil {
		t.Fatal(err)
	}
	if err := initializeVaultCipher(directory); err != nil {
		t.Fatal("partial initialization could not resume", err)
	}
	after, _ = os.ReadFile(filepath.Join(directory, "gocryptfs.diriv"))
	if !bytes.Equal(iv, after) {
		t.Fatal("retry replaced directory IV")
	}
}

func TestVaultWrappedKeyRemovalPreservesPublicMetadata(t *testing.T) {
	directory := t.TempDir()
	if err := initializeVaultCipher(directory); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(directory, "gocryptfs.conf")
	data, _ := os.ReadFile(path)
	var original map[string]json.RawMessage
	if err := json.Unmarshal(data, &original); err != nil {
		t.Fatal(err)
	}
	legacy := make(map[string]json.RawMessage)
	for name, value := range original {
		legacy[name] = value
	}
	legacy["EncryptedKey"] = json.RawMessage(`"c3ludGhldGljLW9ubHk="`)
	legacy["encryptedkey"] = json.RawMessage(`"c3ludGhldGljLW9ubHk="`)
	if err := brokerAtomicJSON(path, legacy, 0400, -1); err != nil {
		t.Fatal(err)
	}
	before, _ := os.Stat(path)
	pinned, err := brokerOpenDir(directory, ".")
	if err != nil {
		t.Fatal(err)
	}
	defer pinned.Close()
	v := VaultConfig{Cipher: "/unreachable", cipherDirectory: pinned}
	if err = removeVaultWrappedKey(v); err != nil {
		t.Fatal(err)
	}
	data, _ = os.ReadFile(path)
	var after map[string]json.RawMessage
	if err = json.Unmarshal(data, &after); err != nil || !reflect.DeepEqual(original, after) {
		t.Fatal("public metadata changed", err)
	}
	info, _ := os.Stat(path)
	if info.Mode() != before.Mode() {
		t.Fatal("config permissions changed")
	}
	if err = removeVaultWrappedKey(v); err != nil {
		t.Fatal("repeat migration failed", err)
	}
	repeated, _ := os.Stat(path)
	if !os.SameFile(info, repeated) {
		t.Fatal("key-free config rewritten")
	}
}

func TestVaultWrappedKeyRemovalRejectsSymlink(t *testing.T) {
	directory := t.TempDir()
	target := filepath.Join(t.TempDir(), "config")
	if err := os.WriteFile(target, []byte(`{"EncryptedKey":"synthetic-only"}`), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(target, filepath.Join(directory, "gocryptfs.conf")); err != nil {
		t.Fatal(err)
	}
	if err := removeVaultWrappedKey(VaultConfig{Cipher: directory}); err == nil {
		t.Fatal("symlink accepted")
	}
}
