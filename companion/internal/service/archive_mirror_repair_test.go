package service

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

func TestArchiveMirrorRepairsLegacyBoundary(t *testing.T) {
	library, archive, _ := archivePeers(t)
	for _, s := range []*Service{library, archive} {
		if err := os.Mkdir(filepath.Join(s.config.Roots[0].Path, "photos"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	out := archiveRequest(library, "POST", "/v1/archive-links", `{"library":{"source":"VPS","path":"/photos"},"archive":{"source":"Samba","path":"/photos"}}`)
	if out.Code != 201 {
		t.Fatal(out.Code, out.Body.String())
	}
	var link ArchiveLink
	if err := json.Unmarshal(out.Body.Bytes(), &link); err != nil {
		t.Fatal(err)
	}
	var original, policy []byte
	if err := archive.db.QueryRow("SELECT body FROM fb_operations WHERE id=?", link.ID).Scan(&original); err != nil {
		t.Fatal(err)
	}
	if err := archive.db.QueryRow("SELECT body FROM fb_operations WHERE id=?", "policy-"+link.ID).Scan(&policy); err != nil {
		t.Fatal(err)
	}
	var envelope map[string]json.RawMessage
	if err := json.Unmarshal(policy, &envelope); err != nil {
		t.Fatal(err)
	}
	delete(envelope, "archiveBoundary")
	legacy, _ := json.Marshal(envelope)
	if _, err := archive.db.Exec("UPDATE fb_operations SET body=? WHERE id=?", legacy, "policy-"+link.ID); err != nil {
		t.Fatal(err)
	}
	archive.vaults = testVaultService().vaults
	archive.vaults.states[0].config.Source = "VPS"
	archive.vaults.states[0].unlocked = false
	archive.vaults.metadataKey = nil
	if _, err := archive.cachedArchivePolicies(); !errors.Is(err, ErrVaultLocked) {
		t.Fatal("legacy mirror must require unavailable protected metadata", err)
	}
	// The authenticated coordinator supplies a complete validated replacement.
	// An older local envelope must not permanently prevent its own upgrade.
	if err := library.syncArchiveMirrors(context.Background()); err != nil {
		t.Fatal("legacy mirror blocked authoritative repair", err)
	}
	var repaired, retained []byte
	archive.db.QueryRow("SELECT body FROM fb_operations WHERE id=?", "policy-"+link.ID).Scan(&repaired)
	archive.db.QueryRow("SELECT body FROM fb_operations WHERE id=?", link.ID).Scan(&retained)
	if !bytes.Equal(policy, repaired) || !bytes.Equal(original, retained) {
		t.Fatal("coordinator bytes or mirror coordinates changed")
	}
	if _, err := archive.decodeRecord(link.ID, "archiveLink", retained); !errors.Is(err, ErrVaultLocked) {
		t.Fatal("repair made protected metadata readable", err)
	}
	if err := archive.guardArchiveWrite("Samba", "/ordinary/new.txt", false); err != nil {
		t.Fatal("ordinary write blocked", err)
	}
	if err := archive.guardArchiveWrite("Samba", "/photos/new.txt", false); !errors.Is(err, ErrArchiveReadOnly) {
		t.Fatal("archive protection lost", err)
	}
}
