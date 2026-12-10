package logging

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestOpenCreatesDirAndAppends(t *testing.T) {
	path := filepath.Join(t.TempDir(), "yok", "alt", "service.log")

	for _, msg := range []string{"birinci", "ikinci"} {
		log, closer, err := Open(path)
		if err != nil {
			t.Fatal(err)
		}
		log.Info(msg)
		if err := closer.Close(); err != nil {
			t.Fatal(err)
		}
	}

	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	lines := strings.Split(strings.TrimSpace(string(b)), "\n")
	if len(lines) != 2 {
		t.Fatalf("satır sayısı = %d, want 2:\n%s", len(lines), b)
	}
	if !strings.Contains(lines[0], "birinci") || !strings.Contains(lines[1], "ikinci") {
		t.Fatalf("beklenmeyen içerik:\n%s", b)
	}
}

func TestOpenAlsoWritesToExtraWriters(t *testing.T) {
	var console strings.Builder
	log, closer, err := Open(filepath.Join(t.TempDir(), "service.log"), &console)
	if err != nil {
		t.Fatal(err)
	}
	defer closer.Close()
	log.Info("konsola da")
	if !strings.Contains(console.String(), "konsola da") {
		t.Fatalf("ek yazıcıya yazılmadı: %q", console.String())
	}
}
