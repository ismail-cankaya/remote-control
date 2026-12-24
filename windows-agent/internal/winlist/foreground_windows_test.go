//go:build windows

package winlist

import (
	"os"
	"path/filepath"
	"testing"
)

// Sistem programı başka adla kopyalanınca aynı kimliği verir; dil dosyası yanında olmasa da.
func TestFileInfoSurvivesRename(t *testing.T) {
	src := filepath.Join(os.Getenv("SystemRoot"), "System32", "notepad.exe")
	b, err := os.ReadFile(src)
	if err != nil {
		t.Skip(err)
	}
	dst := filepath.Join(t.TempDir(), "odev.exe")
	if err := os.WriteFile(dst, b, 0o600); err != nil {
		t.Fatal(err)
	}
	a, c := ReadFileInfo(src).Key(), ReadFileInfo(dst).Key()
	if a == "" || a != c {
		t.Fatalf("%q ≠ %q", a, c)
	}
	if ReadFileInfo(filepath.Join(t.TempDir(), "yok.exe")) != (FileInfo{}) {
		t.Fatal("olmayan dosyadan bilgi çıktı")
	}
}

func TestForeground(t *testing.T) {
	f, ok := Foreground() // masaüstünde ya da ekransız koşuda ok false olabilir
	t.Logf("ön: %+v %v", f, ok)
	if ok && f.Exe == "" && f.Package == "" && f.AUMID == "" {
		t.Fatal("boş kimlik")
	}
}
