package service

import (
	"encoding/json"
	"errors"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestTrashSurvivesRecreatedFilename(t *testing.T) {
	s := testNode(t, "samba")
	root := s.config.Roots[0].Path
	const name = "notes.txt"
	if err := os.WriteFile(filepath.Join(root, name), []byte("original"), 0600); err != nil {
		t.Fatal(err)
	}
	old, err := s.trash(Item{Source: "samba", Path: name}, ID())
	if err != nil {
		t.Fatal(err)
	}
	created := fsRequest(t, s, "POST", "content", "/"+name, strings.NewReader("replacement"), nil)
	if created.Code != 201 {
		t.Fatal(created.Code, created.Body.String())
	}
	s.reconcileTrash()
	if err = s.restore(old.ID); !errors.Is(err, ErrConflict) {
		t.Fatal("restore must preserve the occupied destination", err)
	}
	second, err := s.trash(Item{Source: "samba", Path: name}, ID())
	if err != nil {
		t.Fatal(err)
	}
	s.reconcileTrash()
	req := httptest.NewRequest("GET", "/v1/trash?source=samba", nil)
	req.Header.Set("Authorization", "Bearer "+s.config.Token)
	response := httptest.NewRecorder()
	s.Handler().ServeHTTP(response, req)
	var entries []Trash
	if response.Code != 200 {
		t.Fatal(response.Code, response.Body.String())
	}
	if err = json.Unmarshal(response.Body.Bytes(), &entries); err != nil || len(entries) != 2 {
		t.Fatal("both versions must remain listed", entries, err)
	}
	for _, entry := range []Trash{old, second} {
		want := "original"
		if entry.ID == second.ID {
			want = "replacement"
		}
		data, err := os.ReadFile(filepath.Join(root, trashPath(entry)))
		if err != nil || string(data) != want {
			t.Fatal("trashed bytes changed", entry.ID, string(data), err)
		}
	}
	if err = s.restore(old.ID); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(filepath.Join(root, name))
	if err != nil || string(data) != "original" {
		t.Fatal("original not restored", string(data), err)
	}
}
