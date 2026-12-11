// Package logging, ajan loglarını dosyaya yazan slog kaydedicisini kurar.
package logging

import (
	"io"
	"log/slog"
	"os"
	"path/filepath"

	"remotecontrol/windows-agent/internal/secdir"
)

// Open, path dosyasını (gerekirse klasörleriyle) oluşturur; dosya bağlantıysa (symlink/hard link) reddeder ve sonuna ekleyerek yazan
// metin biçimli bir slog.Logger döner; extra yazıcılara da (örn. debug'da konsol) aynı satırlar gider.
// Dönen Closer dosyayı kapatır.
func Open(path string, extra ...io.Writer) (*slog.Logger, io.Closer, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, nil, err
	}
	f, err := secdir.OpenAppend(path) // symlink/hard link üzerinden yazmayı reddeder
	if err != nil {
		return nil, nil, err
	}
	return slog.New(slog.NewTextHandler(io.MultiWriter(append([]io.Writer{f}, extra...)...), nil)), f, nil
}
