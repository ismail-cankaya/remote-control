//go:build windows

package transfer

import (
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestBackupUploadCreatesParentsAndKeepsTime(t *testing.T) {
	e := newEnv(t, nil)
	p := filepath.Join(e.root, "Yedek", "Telefon", "2026-12", "IMG_1.jpg")
	taken := time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)
	ms := strconv.FormatInt(taken.UnixMilli(), 10)

	r := e.do("HEAD", "/files/upload", pathQ(p, "overwrite", "0", "parents", "1"), nil, nil)
	if r.StatusCode != http.StatusOK || r.Header.Get("Upload-Offset") != "0" {
		t.Fatalf("HEAD: %d", r.StatusCode)
	}
	if _, err := os.Stat(filepath.Join(e.root, "Yedek")); err == nil {
		t.Fatal("HEAD klasör oluşturmamalı")
	}
	r = e.do("PUT", "/files/upload", pathQ(p, "size", "3", "overwrite", "0", "parents", "1", "modified", ms), strings.NewReader("abc"), nil)
	if r.StatusCode != http.StatusCreated {
		t.Fatalf("PUT: %d", r.StatusCode)
	}
	fi, err := os.Stat(p)
	if err != nil || !fi.ModTime().Equal(taken) {
		t.Fatalf("zaman: %v %v", fi, err)
	}
	r = e.do("HEAD", "/files/upload", pathQ(p, "overwrite", "0", "parents", "1"), nil, nil)
	if r.StatusCode != http.StatusConflict || r.Header.Get("Existing-Size") != "3" || r.Header.Get("Existing-Modified") != ms {
		t.Fatalf("çakışma: %d %v", r.StatusCode, r.Header)
	}
}

func TestUploadHeadChecksRoom(t *testing.T) {
	e := newEnv(t, nil)
	huge := strconv.FormatInt(1<<60, 10)
	for _, p := range []string{filepath.Join(e.root, "v.mp4"), filepath.Join(e.root, "yeni", "v.mp4")} {
		for size, want := range map[string]int{huge: http.StatusInsufficientStorage, "10": http.StatusOK, "-1": http.StatusBadRequest} {
			if r := e.do("HEAD", "/files/upload", pathQ(p, "parents", "1", "size", size), nil, nil); r.StatusCode != want {
				t.Errorf("%s size=%s: %d", p, size, r.StatusCode)
			}
		}
	}
}

func TestBackupUploadParentLimits(t *testing.T) {
	e := newEnv(t, nil)
	for name, want := range map[string]int{
		filepath.Join("a", "b", "c", "d", "e", "x.jpg"): http.StatusNotFound,  // çok derin
		filepath.Join("Gizli", "x", "y.jpg"):            http.StatusForbidden, // yasak kök
	} {
		r := e.do("PUT", "/files/upload", pathQ(filepath.Join(e.root, name), "size", "1", "parents", "1"), strings.NewReader("a"), nil)
		if r.StatusCode != want {
			t.Errorf("%s: %d", name, r.StatusCode)
		}
	}
	if left, _ := os.ReadDir(e.root); len(left) != 0 {
		t.Fatalf("klasör kaldı: %v", left)
	}
	p := filepath.Join(e.root, "x.jpg")
	r := e.do("PUT", "/files/upload", pathQ(p, "size", "1", "modified", "dün"), strings.NewReader("a"), nil)
	if r.StatusCode != http.StatusBadRequest {
		t.Fatalf("modified: %d", r.StatusCode)
	}
	// parents verilmezse eski davranış.
	r = e.do("PUT", "/files/upload", pathQ(filepath.Join(e.root, "yok", "x.jpg"), "size", "1"), strings.NewReader("a"), nil)
	if r.StatusCode != http.StatusNotFound {
		t.Fatalf("parents yok: %d", r.StatusCode)
	}
}
