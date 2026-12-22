package main

import (
	"archive/zip"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// exportTarget, "export-logs <yol>" komutunun hedefini denetler: tam yol ve .zip.
func exportTarget(args []string) (string, error) {
	if len(args) != 2 {
		return "", errors.New(usage)
	}
	p := args[1]
	if !filepath.IsAbs(p) || !strings.EqualFold(filepath.Ext(p), ".zip") {
		return "", fmt.Errorf("hedef, .zip ile biten tam bir yol olmalı: %q", p)
	}
	return p, nil
}

// exportLogs, logDir'deki *.log dosyalarını yeni bir zip dosyasına kopyalar (ADR-0036 §8).
// Yönetici haklarıyla çalışır: hedef zaten varsa üzerine yazmaz.
func exportLogs(logDir, target string) error {
	return exportWith(logDir, target, writeZip)
}

type logFile struct {
	name string
	path string
	mod  time.Time
}

func exportWith(logDir, target string, write func(io.Writer, []logFile) error) error {
	files, err := findLogs(logDir)
	if err != nil {
		return err
	}
	if len(files) == 0 {
		return errors.New("günlük dosyası yok")
	}
	f, err := os.OpenFile(target, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	if err := errors.Join(write(f, files), f.Close()); err != nil {
		_ = os.Remove(target) // yarım kalan dosya bu çağrıda oluşturuldu
		return err
	}
	return nil
}

// findLogs yalnız klasörün kendisindeki normal *.log dosyalarını döner; bağlantılar atlanır.
func findLogs(dir string) ([]logFile, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	var out []logFile
	for _, e := range entries {
		if !strings.EqualFold(filepath.Ext(e.Name()), ".log") {
			continue
		}
		info, err := e.Info() // Lstat: bağlantıyı izlemez
		if err != nil {
			return nil, err
		}
		if info.Mode().IsRegular() {
			out = append(out, logFile{e.Name(), filepath.Join(dir, e.Name()), info.ModTime()})
		}
	}
	return out, nil
}

func writeZip(w io.Writer, files []logFile) error {
	z := zip.NewWriter(w)
	for _, lf := range files {
		if err := addFile(z, lf); err != nil {
			return err
		}
	}
	return z.Close()
}

func addFile(z *zip.Writer, lf logFile) error {
	src, err := os.Open(lf.path) // Go paylaşımlı açar: servisin yazdığı dosya da okunur
	if err != nil {
		return err
	}
	defer src.Close()
	dst, err := z.CreateHeader(&zip.FileHeader{Name: lf.name, Method: zip.Deflate, Modified: lf.mod})
	if err != nil {
		return err
	}
	_, err = io.Copy(dst, src)
	return err
}
