package service

import (
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"strings"
	"testing"
)

func TestParkedArchivePolicyKeepsOrdinaryFilesystemWritable(t *testing.T) {
	s, _ := filesystemFixture(t)
	owner := testVaultService()
	original := []byte(`{"vaultRecord":1,"id":"locked-link","sources":["Protected"],"nonce":"","ciphertext":""}`)
	hash := sha256.Sum256(original)
	policy := archivePolicy{Link: "locked-link", Revision: hex.EncodeToString(hash[:]), Library: ArchiveEndpoint{Source: "Protected", Vault: "archive", Path: "/private-library"}, Target: archiveTarget{Backend: "samba", VaultID: "parked", Base: "/private-archive"}}
	plain, _ := json.Marshal(policy)
	encoded, err := owner.encodeArchivePolicy("policy-locked-link", policy, plain)
	if err != nil {
		t.Fatal(err)
	}
	// A locked broker deliberately omits parked vaults from its path snapshot
	// and forgets its metadata key. No full-source legacy vault substitutes here.
	s.vaults = &vaultManager{}
	s.db, err = sql.Open("locked-preview-policy", string(encoded))
	if err != nil {
		t.Fatal(err)
	}
	defer s.db.Close()
	for _, tc := range []struct {
		method, route, path, body string
		status                    int
	}{
		{"POST", "folders", "/Ordinary", "", 201},
		{"POST", "content", "/Ordinary/file.txt", "ordinary upload", 201},
		{"GET", "content", "/Ordinary/file.txt", "", 200},
		{"POST", "move", "/", `{"source":"samba","from":"/Ordinary/file.txt","to":"/Ordinary/renamed.txt"}`, 204},
		{"GET", "resources", "/", "", 200},
		{"POST", "content", "/.filebeans-vaults/secret.txt", "blocked", 400},
	} {
		out := fsRequest(t, s, tc.method, tc.route, tc.path, strings.NewReader(tc.body), nil)
		if out.Code != tc.status {
			t.Fatalf("%+v: %d %s", tc, out.Code, out.Body.String())
		}
		if tc.route == "resources" && strings.Contains(out.Body.String(), `"archiveRole":"archive"`) {
			t.Fatal("parked archive marked ordinary storage read-only", out.Body.String())
		}
	}
	route := "uploads/12345678-1234-1234-1234-123456789abc"
	for _, tc := range []struct {
		method, route, body string
		headers             map[string]string
		status              int
	}{
		{"POST", route, `{"size":3}`, nil, 200},
		{"PUT", route, "abc", map[string]string{"Content-Range": "bytes 0-2/3"}, 200},
		{"POST", route + "/complete", "", nil, 200},
		{"DELETE", route, "", nil, 204},
	} {
		out := fsRequest(t, s, tc.method, tc.route, "/Ordinary/chunk.bin", strings.NewReader(tc.body), tc.headers)
		if out.Code != tc.status {
			t.Fatalf("%s %s: %d %s", tc.method, tc.route, out.Code, out.Body.String())
		}
	}
}
