package transfer

import (
	"encoding/json"
	"errors"
	"log/slog"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"time"
)

// partIndex, ajanın oluşturduğu yarım yükleme dosyalarının kalıcı kaydıdır.
// Temizlik diskleri taramak yerine bu kayda bakar; ayrıca devam eden
// yüklemenin ilk bildirilen boyutunu saklar.
type partIndex struct {
	path string
	log  *slog.Logger

	mu    sync.Mutex
	parts map[string]partInfo
}

type partInfo struct {
	Size int64 `json:"size"`
	// Modified, eşitlenen dosyanın zamanıdır (epoch ms): boyu aynı kalan yeni içerik eski yarımın
	// üstüne eklenmesin.
	Modified int64     `json:"modified,omitempty"`
	Created  time.Time `json:"created"`
}

func loadIndex(path string, log *slog.Logger) *partIndex {
	x := &partIndex{path: path, log: log, parts: map[string]partInfo{}}
	if path == "" {
		return x
	}
	b, err := os.ReadFile(path)
	if err != nil {
		if !errors.Is(err, os.ErrNotExist) {
			log.Warn("yükleme kaydı okunamadı", "err", err)
		}
		return x
	}
	if err := json.Unmarshal(b, &x.parts); err != nil {
		log.Warn("yükleme kaydı bozuk; yok sayıldı", "err", err)
		x.parts = map[string]partInfo{}
	}
	return x
}

func (x *partIndex) size(part string) (int64, bool) {
	x.mu.Lock()
	defer x.mu.Unlock()
	p, ok := x.parts[part]
	return p.Size, ok
}

// same, yarım yüklemenin size ve modified'lı dosyaya ait olduğudur.
func (x *partIndex) same(part, size, modified string) bool {
	x.mu.Lock()
	defer x.mu.Unlock()
	p, ok := x.parts[part]
	return ok && strconv.FormatInt(p.Size, 10) == size && strconv.FormatInt(p.Modified, 10) == modified
}

func (x *partIndex) put(part string, size, modified int64, now time.Time) {
	x.mu.Lock()
	defer x.mu.Unlock()
	if p, ok := x.parts[part]; ok && p.Size == size && p.Modified == modified {
		return
	}
	x.parts[part] = partInfo{Size: size, Modified: modified, Created: now}
	x.saveLocked()
}

func (x *partIndex) remove(part string) {
	x.mu.Lock()
	defer x.mu.Unlock()
	if _, ok := x.parts[part]; ok {
		delete(x.parts, part)
		x.saveLocked()
	}
}

func (x *partIndex) saveLocked() {
	if x.path == "" {
		return
	}
	b, err := json.Marshal(x.parts)
	if err == nil {
		tmp := x.path + ".tmp"
		if err = os.MkdirAll(filepath.Dir(x.path), 0o700); err == nil {
			if err = os.WriteFile(tmp, b, 0o600); err == nil {
				err = os.Rename(tmp, x.path)
			}
		}
	}
	if err != nil {
		x.log.Warn("yükleme kaydı yazılamadı", "err", err)
	}
}

// Cleanup, StaleAfter süresince dokunulmamış .rcpart dosyalarını siler ve
// artık olmayanları kayıttan düşer. Ajan başlarken ve günde bir çağırır.
func (h *Handler) Cleanup() error {
	x := h.index
	limit := h.opts.Now().Add(-h.opts.StaleAfter)
	x.mu.Lock()
	defer x.mu.Unlock()
	changed := false
	var errs []error
	for part := range x.parts {
		if h.isBusy(lowerTarget(part)) {
			continue
		}
		fi, err := os.Stat(part)
		switch {
		case errors.Is(err, os.ErrNotExist):
			delete(x.parts, part)
			changed = true
		case err != nil:
			errs = append(errs, err)
		case fi.ModTime().Before(limit):
			if err := os.Remove(part); err != nil {
				errs = append(errs, err)
				continue
			}
			h.log.Info("eski yarım yükleme silindi", "path", part)
			delete(x.parts, part)
			changed = true
		}
	}
	if changed {
		x.saveLocked()
	}
	return errors.Join(errs...)
}
