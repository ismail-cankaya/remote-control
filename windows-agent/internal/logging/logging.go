// Package logging, ajan loglarını dosyaya yazan slog kaydedicisini kurar.
package logging

import (
	"io"
	"log/slog"
	"os"
	"path/filepath"
)

// Open, path dosyasını (gerekirse klasörleriyle) oluşturur ve sonuna ekleyerek yazan
// metin biçimli bir slog.Logger döner; extra yazıcılara da (örn. debug'da konsol) aynı satırlar gider.
// Dönen Closer dosyayı kapatır.
func Open(path string, extra ...io.Writer) (*slog.Logger, io.Closer, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, nil, err
	}
	f, err := os.OpenFile(path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	if err != nil {
		return nil, nil, err
	}
	return slog.New(slog.NewTextHandler(io.MultiWriter(append([]io.Writer{f}, extra...)...), nil)), f, nil
}
