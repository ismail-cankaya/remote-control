//go:build windows

package transfer

import (
	"encoding/json"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/fsops"
)

func syncQ(root, rel string, kv ...string) url.Values {
	q := url.Values{"root": {root}, "rel": {rel}}
	for i := 0; i+1 < len(kv); i += 2 {
		q.Set(kv[i], kv[i+1])
	}
	return q
}

func ms(t *testing.T, p string) string {
	t.Helper()
	fi, err := os.Stat(p)
	if err != nil {
		t.Fatal(err)
	}
	return strconv.FormatInt(fi.ModTime().UnixMilli(), 10)
}

func read(t *testing.T, p string) string {
	t.Helper()
	b, err := os.ReadFile(p)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

var syncNow = time.Date(2026, 12, 25, 12, 0, 0, 0, time.Local)

func newSyncEnv(t *testing.T) (*env, string, string) {
	e := newEnv(t, func(o *Options) { o.Now = func() time.Time { return syncNow } })
	e.file("Ev/a.txt", "bir")
	root := filepath.Join(e.root, "Ev")
	return e, root, filepath.Join(root, fsops.SyncTrash, "2026-12-25")
}

func TestSyncList(t *testing.T) {
	e, root, _ := newSyncEnv(t)
	e.file("Ev/alt/ç/b.txt", "iki!")
	e.file("Ev/yarim.txt.rcpart", "x")
	e.file(filepath.Join("Ev", fsops.SyncTrash, "2026-11-01", "eski.txt"), "x")
	e.file(filepath.Join("Ev", fsops.SyncTrash, "2026-12-20", "yeni.txt"), "x")
	e.file(filepath.Join("Ev", fsops.SyncTrash, "notlarim", "n.txt"), "x")
	r := e.do("GET", "/files/sync", url.Values{"root": {root}}, nil, nil)
	var got struct{ Files []fsops.SyncFile }
	if err := json.NewDecoder(r.Body).Decode(&got); err != nil || r.StatusCode != 200 {
		t.Fatal(r.StatusCode, err)
	}
	if len(got.Files) != 2 || got.Files[0].Path != "a.txt" || got.Files[1].Path != "alt/ç/b.txt" || got.Files[1].Size != 4 ||
		strconv.FormatInt(got.Files[0].Modified, 10) != ms(t, filepath.Join(root, "a.txt")) {
		t.Fatalf("%+v", got.Files)
	}
	left, _ := os.ReadDir(filepath.Join(root, fsops.SyncTrash))
	if len(left) != 2 { // yalnız süresi dolan gün silinir
		t.Fatalf("çöp: %v", left)
	}
	for root, want := range map[string]int{
		filepath.Join(e.root, "yok"): 404, filepath.Join(root, "a.txt"): 400, `C:\`: 400, filepath.Join(e.root, "Gizli"): 403,
	} {
		if r := e.do("GET", "/files/sync", url.Values{"root": {root}}, nil, nil); r.StatusCode != want {
			t.Errorf("%s: %d", root, r.StatusCode)
		}
	}
}

func TestSyncUploadNewAndReplace(t *testing.T) {
	e, root, trash := newSyncEnv(t)
	when := "1790000000123"
	// Yeni dosya: derin klasörler açılır.
	r := e.do("PUT", "/files/upload", syncQ(root, "1/2/3/4/5/6/n.txt", "size", "3", "modified", when), strings.NewReader("yep"), nil)
	n := filepath.Join(root, `1\2\3\4\5\6\n.txt`)
	if r.StatusCode != 201 || read(t, n) != "yep" || ms(t, n) != when || r.Header.Get("Existing-Modified") != when {
		t.Fatal(r.StatusCode, r.Header)
	}
	a := filepath.Join(root, "a.txt")
	// Telefonun bilmediği bir dosyanın üstüne yazılmaz.
	r = e.do("PUT", "/files/upload", syncQ(root, "a.txt", "size", "3", "modified", when), strings.NewReader("yep"), nil)
	if r.StatusCode != 409 || read(t, a) != "bir" {
		t.Fatal(r.StatusCode)
	}
	r = e.do("PUT", "/files/upload", syncQ(root, "a.txt", "size", "3", "modified", when, "oldSize", "3", "oldModified", "5"), strings.NewReader("yep"), nil)
	if r.StatusCode != 409 || read(t, a) != "bir" {
		t.Fatal(r.StatusCode)
	}
	if _, err := os.Stat(a + partSuffix); err == nil {
		t.Fatal("yarım kaldı")
	}
	r = e.do("PUT", "/files/upload", syncQ(root, "a.txt", "size", "3", "modified", when, "oldSize", "3", "oldModified", ms(t, a)), strings.NewReader("iki"), nil)
	if r.StatusCode != 201 || read(t, a) != "iki" || read(t, filepath.Join(trash, "a.txt")) != "bir" {
		t.Fatal(r.StatusCode)
	}
	for rel, want := range map[string]int{"../x": 400, `a\b`: 400, "": 400, fsops.SyncTrash + "/x": 400} {
		if r := e.do("PUT", "/files/upload", syncQ(root, rel, "size", "1"), strings.NewReader("x"), nil); r.StatusCode != want {
			t.Errorf("%q: %d", rel, r.StatusCode)
		}
	}
	// Klasör sökülmüşse yeniden açılmaz.
	r = e.do("PUT", "/files/upload", syncQ(filepath.Join(e.root, "yok"), "a.txt", "size", "1"), strings.NewReader("x"), nil)
	if r.StatusCode != 404 {
		t.Fatal(r.StatusCode)
	}
}

func TestSyncUploadResumesOnlySameVersion(t *testing.T) {
	e, root, _ := newSyncEnv(t)
	q := func(m string) url.Values { return syncQ(root, "b.bin", "size", "6", "modified", m) }
	r := e.do("PUT", "/files/upload", q("1790000000000"), strings.NewReader("abc"), map[string]string{"Content-Range": "bytes 0-2/6"})
	if r.StatusCode != 204 {
		t.Fatal(r.StatusCode)
	}
	if r = e.do("HEAD", "/files/upload", q("1790000000000"), nil, nil); r.Header.Get("Upload-Offset") != "3" {
		t.Fatal(r.Header)
	}
	if r = e.do("HEAD", "/files/upload", q("1790000009000"), nil, nil); r.Header.Get("Upload-Offset") != "0" {
		t.Fatal(r.Header)
	}
}

func TestSyncDelete(t *testing.T) {
	e, root, trash := newSyncEnv(t)
	p := e.file("Ev/alt/b.txt", "iki")
	if r := e.do("DELETE", "/files/sync", syncQ(root, "alt/b.txt", "size", "3", "modified", "1"), nil, nil); r.StatusCode != 409 || read(t, p) != "iki" {
		t.Fatal(r.StatusCode)
	}
	if r := e.do("DELETE", "/files/sync", syncQ(root, "alt/b.txt", "size", "3", "modified", ms(t, p)), nil, nil); r.StatusCode != 204 {
		t.Fatal(r.StatusCode)
	}
	if read(t, filepath.Join(trash, "alt", "b.txt")) != "iki" {
		t.Fatal("çöpte yok")
	}
	if _, err := os.Stat(filepath.Dir(p)); err == nil {
		t.Fatal("boş klasör kaldı")
	}
	// Aynı ad ikinci kez silinince ilki ezilmez.
	p = e.file("Ev/alt/b.txt", "yeni")
	if r := e.do("DELETE", "/files/sync", syncQ(root, "alt/b.txt", "size", "4", "modified", ms(t, p)), nil, nil); r.StatusCode != 204 {
		t.Fatal(r.StatusCode)
	}
	if read(t, filepath.Join(trash, "alt", "b.txt")) != "iki" || read(t, filepath.Join(trash, "alt", "b (1).txt")) != "yeni" {
		t.Fatal("çöpteki dosya ezildi")
	}
	if r := e.do("DELETE", "/files/sync", syncQ(root, "alt/b.txt", "size", "4", "modified", "1"), nil, nil); r.StatusCode != 404 {
		t.Fatal(r.StatusCode)
	}
	if r := e.do("GET", "/files/sync/hash", syncQ(root, "a.txt"), nil, nil); r.StatusCode != 200 ||
		!strings.Contains(body(t, r), "697fedd529224fd85551fef5935e6a6ffcdd1e1a3190b9dbfb25556196f6d7dc") {
		t.Fatal(r.StatusCode)
	}
	if r := e.do("POST", "/files/sync", url.Values{"root": {root}}, nil, nil); r.StatusCode != http.StatusMethodNotAllowed {
		t.Fatal(r.StatusCode)
	}
}
