//go:build windows

package transfer

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/url"
	"os"
	"strconv"

	"remotecontrol/windows-agent/internal/fsops"
	"remotecontrol/windows-agent/internal/protocol"
)

// syncList (GET /files/sync) klasördeki dosyaları döner ve çöpün süresi dolanlarını siler.
func (h *Handler) syncList(w http.ResponseWriter, r *http.Request) {
	root := r.URL.Query().Get("root")
	files, err := h.fs.SyncTree(r.Context(), root)
	if err != nil {
		h.log.Warn("eşitleme listesi okunamadı", "err", err)
		writeSyncErr(w, err)
		return
	}
	if err := h.fs.SyncPurge(root, h.opts.Now()); err != nil {
		h.log.Warn("eşitleme çöpü temizlenemedi", "err", err)
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"files": files})
}

// syncHash (GET /files/sync/hash) iki yanda da duran aynı boydaki dosyaları ayırt etmeye yarar.
func (h *Handler) syncHash(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	p, err := h.fs.SyncPath(q.Get("root"), q.Get("rel"))
	if err == nil {
		p, err = h.fs.ResolveEntry(p, false)
	}
	if err != nil {
		writeSyncErr(w, err)
		return
	}
	f, err := os.Open(p)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	defer f.Close()
	sum := sha256.New()
	if _, err := io.Copy(sum, f); err != nil {
		writeFsErr(w, err)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]string{"sha256": hex.EncodeToString(sum.Sum(nil))})
}

// syncDelete (DELETE /files/sync) dosyayı çöpe taşır; size ve modified tutmazsa dokunmaz.
func (h *Handler) syncDelete(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	known, err := knownFile(q.Get("size"), q.Get("modified"))
	if err == nil {
		err = h.fs.SyncTrashFile(q.Get("root"), q.Get("rel"), known.Size, known.Modified, h.opts.Now())
	}
	if err != nil {
		writeSyncErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func knownFile(size, modified string) (*fsops.SyncFile, error) {
	s, err1 := strconv.ParseInt(size, 10, 64)
	m, err2 := strconv.ParseInt(modified, 10, 64)
	if err1 != nil || err2 != nil {
		return nil, fsops.ErrInvalidPath
	}
	return &fsops.SyncFile{Size: s, Modified: m}, nil
}

// uploadPath, yüklemenin hedefidir. Eşitlemede `root` ve `rel` verilir; kök var olmalıdır.
func (h *Handler) uploadPath(q url.Values) (path string, sync bool, err error) {
	if !q.Has("root") {
		return q.Get("path"), false, nil
	}
	path, err = h.fs.SyncPath(q.Get("root"), q.Get("rel"))
	return path, true, err
}

// finishSync, eşitlenen dosyayı yerine koyar; eski hâli çöpe gider. Yanıt yeni dosyanın diskteki
// boyutunu ve zamanını taşır (FAT32 zamanı yuvarlar).
func (h *Handler) finishSync(w http.ResponseWriter, q url.Values, part string) bool {
	var expect *fsops.SyncFile
	var err error
	if q.Has("oldSize") {
		expect, err = knownFile(q.Get("oldSize"), q.Get("oldModified"))
	}
	if err == nil {
		err = h.fs.SyncReplace(q.Get("root"), q.Get("rel"), part, expect, h.opts.Now())
	}
	if err != nil {
		if errors.Is(err, fsops.ErrChanged) || errors.Is(err, fsops.ErrExists) {
			os.Remove(part)
			h.index.remove(part)
		}
		writeSyncErr(w, err)
		return false
	}
	return true
}

func writeSyncErr(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, fsops.ErrChanged):
		writeErr(w, http.StatusConflict, protocol.CodeConflict, "Dosya bu arada değişti")
	case errors.Is(err, fsops.ErrTooMany):
		writeErr(w, http.StatusRequestEntityTooLarge, protocol.CodeInvalidParams, "Klasörde çok fazla dosya var")
	default:
		writeFsErr(w, err)
	}
}
