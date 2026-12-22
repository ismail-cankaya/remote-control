package main

import (
	"archive/zip"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func writeFile(t *testing.T, path, text string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatal(err)
	}
}

func zipEntries(t *testing.T, path string) map[string]string {
	t.Helper()
	r, err := zip.OpenReader(path)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	out := map[string]string{}
	for _, f := range r.File {
		rc, err := f.Open()
		if err != nil {
			t.Fatal(err)
		}
		b, err := io.ReadAll(rc)
		rc.Close()
		if err != nil {
			t.Fatal(err)
		}
		out[f.Name] = string(b)
	}
	return out
}

func TestExportLogsOnlyLogFiles(t *testing.T) {
	data := t.TempDir()
	logs := filepath.Join(data, "logs")
	writeFile(t, filepath.Join(logs, "service.log"), "servis")
	writeFile(t, filepath.Join(logs, "screen.LOG"), "ekran")
	// Yanlışlıkla günlük klasörüne düşse bile gizli dosyalar çıkmaz.
	for _, f := range []string{"admin.token", "config.json", "identity.key", "paired.json"} {
		writeFile(t, filepath.Join(data, f), "gizli")
		writeFile(t, filepath.Join(logs, f), "gizli")
	}
	writeFile(t, filepath.Join(logs, "alt", "x.log"), "alt klasör")
	if err := os.Mkdir(filepath.Join(logs, "klasor.log"), 0o700); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(t.TempDir(), "günlük dosyası.zip")
	if err := exportLogs(logs, target); err != nil {
		t.Fatal(err)
	}
	got := zipEntries(t, target)
	if len(got) != 2 || got["service.log"] != "servis" || got["screen.LOG"] != "ekran" {
		t.Fatalf("zip = %v", got)
	}
}

func TestExportLogsReadsOpenLog(t *testing.T) {
	logs := t.TempDir()
	f, err := os.OpenFile(filepath.Join(logs, "service.log"), os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	if _, err := f.WriteString("satır\n"); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(t.TempDir(), "g.zip")
	if err := exportLogs(logs, target); err != nil {
		t.Fatal(err)
	}
	if got := zipEntries(t, target)["service.log"]; got != "satır\n" {
		t.Fatalf("içerik = %q", got)
	}
}

func TestExportLogsKeepsExistingTarget(t *testing.T) {
	logs := t.TempDir()
	writeFile(t, filepath.Join(logs, "service.log"), "x")
	target := filepath.Join(t.TempDir(), "var.zip")
	writeFile(t, target, "kullanıcının dosyası")
	if err := exportLogs(logs, target); err == nil {
		t.Fatal("var olan hedefin üzerine yazıldı")
	}
	if b, _ := os.ReadFile(target); string(b) != "kullanıcının dosyası" {
		t.Fatalf("hedef değişti: %q", b)
	}
}

func TestExportLogsSkipsSymlink(t *testing.T) {
	logs, other := t.TempDir(), t.TempDir()
	writeFile(t, filepath.Join(other, "admin.token"), "gizli")
	writeFile(t, filepath.Join(logs, "service.log"), "x")
	if err := os.Symlink(filepath.Join(other, "admin.token"), filepath.Join(logs, "link.log")); err != nil {
		t.Skipf("sembolik bağlantı oluşturulamadı: %v", err)
	}
	target := filepath.Join(t.TempDir(), "g.zip")
	if err := exportLogs(logs, target); err != nil {
		t.Fatal(err)
	}
	if got := zipEntries(t, target); len(got) != 1 || got["service.log"] != "x" {
		t.Fatalf("zip = %v", got)
	}
}

func TestExportLogsFailureLeavesNothing(t *testing.T) {
	target := filepath.Join(t.TempDir(), "g.zip")
	if err := exportLogs(filepath.Join(t.TempDir(), "yok"), target); err == nil {
		t.Fatal("olmayan klasör hata vermedi")
	}
	if _, err := os.Stat(target); !os.IsNotExist(err) {
		t.Fatalf("hedef oluştu: %v", err)
	}
	// Yazma sırasında hata: kapalı dosya.
	logs := t.TempDir()
	writeFile(t, filepath.Join(logs, "service.log"), "x")
	broken := func(io.Writer, []logFile) error { return io.ErrShortWrite }
	if err := exportWith(logs, target, broken); err == nil {
		t.Fatal("yazma hatası dönmedi")
	}
	if _, err := os.Stat(target); !os.IsNotExist(err) {
		t.Fatal("yarım zip kaldı")
	}
	if err := exportLogs(t.TempDir(), target); err == nil {
		t.Fatal("günlük yokken boş zip üretildi")
	}
}

func TestExportLogsCleanupStaysInFolder(t *testing.T) {
	// Yazma sürerken üst klasör değiştirilirse aynı adlı başka dosya silinmez.
	base, logs := t.TempDir(), t.TempDir()
	writeFile(t, filepath.Join(logs, "service.log"), "x")
	dir, moved := filepath.Join(base, "d"), filepath.Join(base, "eski")
	if err := os.Mkdir(dir, 0o700); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(dir, "g.zip")
	swapped := false
	broken := func(io.Writer, []logFile) error {
		if os.Rename(dir, moved) == nil {
			swapped = true
			writeFile(t, target, "başkasının dosyası")
		}
		return io.ErrShortWrite
	}
	if err := exportWith(logs, target, broken); err == nil {
		t.Fatal("yazma hatası dönmedi")
	}
	if !swapped {
		t.Skip("açık dosyanın klasörü taşınamadı")
	}
	if b, _ := os.ReadFile(target); string(b) != "başkasının dosyası" {
		t.Fatalf("başka dosya silindi: %q", b)
	}
	// Taşınan yarım zip'in silindiğine bakılmaz: Wine, tutamaçla silmeyi de eski yoldan yapar.
}

func TestExportTarget(t *testing.T) {
	dir := t.TempDir()
	if _, err := exportTarget([]string{"export-logs"}); err == nil || !strings.Contains(err.Error(), "kullanım") {
		t.Errorf("yolsuz: %v", err)
	}
	bad := []string{"", "g.zip", filepath.Join(dir, "g.txt")}
	for _, p := range bad {
		if _, err := exportTarget([]string{"export-logs", p}); err == nil {
			t.Errorf("%q kabul edildi", p)
		}
	}
	if _, err := exportTarget([]string{"export-logs", filepath.Join(dir, "a.zip"), "fazla"}); err == nil {
		t.Error("fazla argüman kabul edildi")
	}
	ok := filepath.Join(dir, "a.ZIP")
	if got, err := exportTarget([]string{"export-logs", ok}); err != nil || got != ok {
		t.Errorf("%q, %v", got, err)
	}
	if !slices.Contains([]command{cmdExportLogs}, must(parseCommand([]string{"export-logs", ok}))) {
		t.Error("komut tanınmadı")
	}
}

func must(c command, err error) command {
	if err != nil {
		panic(err)
	}
	return c
}
