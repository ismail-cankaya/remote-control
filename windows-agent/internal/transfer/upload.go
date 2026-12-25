//go:build windows

package transfer

import (
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/fsops"
	"remotecontrol/windows-agent/internal/protocol"
)

const partSuffix = ".rcpart"

var contentRangeRe = regexp.MustCompile(`^bytes (\d+)-(\d+)/(\d+)$`)

// uploadOffset (HEAD) yarım yüklemenin alınan bayt sayısını bildirir.
// overwrite verilmişse PUT'un çakışma denetimini önceden yapar: PUT hatayı
// gövdeyi okumadan verdiği için istemci yazarken bağlantı kopar ve yanıtı
// göremeyebilir; çakışmayı gövde göndermeden burada öğrenir.
func (h *Handler) uploadOffset(w http.ResponseWriter, r *http.Request, client string) {
	q := r.URL.Query()
	path, sync, err := h.uploadPath(q)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	target, err := h.fs.ResolveEntry(path, true)
	if (sync || q.Get("parents") == "1") && errors.Is(err, fsops.ErrNotFound) {
		// Üst klasörü PUT oluşturur; henüz hiçbir şey alınmadı.
		if !h.roomFor(w, path, q.Get("size"), 0) {
			return
		}
		w.Header().Set("Upload-Offset", "0")
		w.WriteHeader(http.StatusOK)
		return
	}
	if err != nil {
		writeFsErr(w, err)
		return
	}
	// Aynı kumandanın süren yüklemesi (kesilmiş ama henüz kapanmamış PUT) bitene
	// kadar beklenir; yoksa ofset eksik okunur ya da çakışma sanılır.
	free := h.waitFree(r.Context(), strings.ToLower(target), client, false)
	if ow := q.Get("overwrite"); ow != "" {
		if !free {
			writeErr(w, http.StatusConflict, protocol.CodeConflict, "Bu hedefe başka bir yükleme sürüyor")
			return
		}
		if fi, err := os.Lstat(target); err == nil && (fi.IsDir() || ow != "1") {
			describeExisting(w, fi)
			writeErr(w, http.StatusConflict, protocol.CodeConflict, "Hedef zaten var")
			return
		}
	}
	var off int64
	if fi, err := os.Stat(target + partSuffix); err == nil {
		off = fi.Size()
		if sync && !h.index.same(target+partSuffix, q.Get("size"), q.Get("modified")) {
			off = 0 // başka bir sürümün yarımı
		}
	}
	if !h.roomFor(w, target, q.Get("size"), off) {
		return
	}
	w.Header().Set("Upload-Offset", strconv.FormatInt(off, 10))
	w.WriteHeader(http.StatusOK)
}

// roomFor, size verildiyse kalan baytların diske sığacağını denetler; sığmazsa ya da sürücü
// yoksa yanıtı yazar ve false döner.
func (h *Handler) roomFor(w http.ResponseWriter, path, size string, off int64) bool {
	if size == "" {
		return true
	}
	n, err := strconv.ParseInt(size, 10, 64)
	if err != nil || n < 0 {
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz boyut")
		return false
	}
	root, err := windows.UTF16PtrFromString(filepath.VolumeName(path) + `\`)
	if err != nil {
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz yol")
		return false
	}
	var free uint64
	if err := windows.GetDiskFreeSpaceEx(root, &free, nil, nil); err != nil {
		writeErr(w, http.StatusNotFound, protocol.CodeNotFound, "Sürücü yok")
		return false
	}
	if n > off && uint64(n-off) > free {
		writeErr(w, http.StatusInsufficientStorage, protocol.CodeConflict, "Diskte yer yok")
		return false
	}
	return true
}

// upload (PUT) gövdeyi .rcpart dosyasına yazar; son bayt gelince boyutu
// doğrular ve dosyayı hedefe taşır.
func (h *Handler) upload(w http.ResponseWriter, r *http.Request, client string) {
	q := r.URL.Query()
	path, sync, err := h.uploadPath(q)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	if sync {
		err = h.fs.EnsureSyncParent(path)
	} else if q.Get("parents") == "1" {
		err = h.fs.EnsureParent(path)
	}
	if err != nil {
		writeFsErr(w, err)
		return
	}
	target, err := h.fs.ResolveEntry(path, true)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	var modified time.Time
	if m := q.Get("modified"); m != "" {
		ms, err := strconv.ParseInt(m, 10, 64)
		if err != nil || ms <= 0 || ms > 1<<42 {
			writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz modified")
			return
		}
		modified = time.UnixMilli(ms)
	}
	size, err := strconv.ParseInt(q.Get("size"), 10, 64)
	if err != nil || size < 0 {
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz boyut")
		return
	}
	overwrite := sync || q.Get("overwrite") == "1"

	key := strings.ToLower(target)
	if !h.waitFree(r.Context(), key, client, true) {
		writeErr(w, http.StatusConflict, protocol.CodeConflict, "Bu hedefe başka bir yükleme sürüyor")
		return
	}
	defer h.free(key)

	if fi, err := os.Lstat(target); err == nil && (fi.IsDir() || !overwrite) {
		writeErr(w, http.StatusConflict, protocol.CodeConflict, "Hedef zaten var")
		return
	}

	part := target + partSuffix
	var cur int64
	partExists := false
	if fi, err := os.Stat(part); err == nil {
		cur, partExists = fi.Size(), true
	}

	var start int64
	if cr := r.Header.Get("Content-Range"); cr != "" {
		m := contentRangeRe.FindStringSubmatch(cr)
		if m == nil {
			writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz Content-Range")
			return
		}
		s, _ := strconv.ParseInt(m[1], 10, 64)
		e, _ := strconv.ParseInt(m[2], 10, 64)
		total, _ := strconv.ParseInt(m[3], 10, 64)
		if total != size || e < s || e >= size {
			writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Content-Range boyutla uyuşmuyor")
			return
		}
		if s != cur {
			w.Header().Set("Upload-Offset", strconv.FormatInt(cur, 10))
			writeErr(w, http.StatusConflict, protocol.CodeConflict, "Yükleme ofseti uyuşmuyor")
			return
		}
		start = s
	}
	if start > 0 {
		if rec, ok := h.index.size(part); ok && rec != size {
			writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Yarım yüklemenin boyutu farklı")
			return
		}
	}

	f, err := os.OpenFile(part, os.O_CREATE|os.O_WRONLY, 0o644)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	if !partExists {
		setAttrs(part, windows.FILE_ATTRIBUTE_HIDDEN)
	}
	var ms int64
	if sync && !modified.IsZero() {
		ms = modified.UnixMilli()
	}
	h.index.put(part, size, ms, h.opts.Now())
	if start == 0 {
		if err := f.Truncate(0); err != nil {
			f.Close()
			writeFsErr(w, err)
			return
		}
	}
	if _, err := f.Seek(start, io.SeekStart); err != nil {
		f.Close()
		writeFsErr(w, err)
		return
	}
	n, cerr := io.Copy(f, io.LimitReader(r.Body, size-start+1))
	if start+n > size {
		f.Close()
		os.Remove(part)
		h.index.remove(part)
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Gövde bildirilen boyutu aşıyor")
		return
	}
	serr := f.Sync()
	f.Close()
	if cerr != nil || serr != nil {
		// Bağlantı koptu: alınan baytlar .rcpart'ta kalır, kumanda HEAD ile devam eder.
		h.log.Info("yükleme kesildi", "path", target, "offset", start+n, "err", errors.Join(cerr, serr))
		return
	}
	cur = start + n
	w.Header().Set("Upload-Offset", strconv.FormatInt(cur, 10))
	if cur < size {
		w.WriteHeader(http.StatusNoContent)
		return
	}

	if sync {
		// Önce part'a yazılır: hedef yerine konunca zamanı hazır olsun.
		setAttrs(part, windows.FILE_ATTRIBUTE_NORMAL)
		if !modified.IsZero() {
			if err := os.Chtimes(part, modified, modified); err != nil {
				h.log.Warn("değişiklik zamanı yazılamadı", "path", target, "err", err)
			}
		}
		if !h.finishSync(w, q, part) {
			return
		}
		h.index.remove(part)
		if fi, err := os.Lstat(target); err == nil {
			describeExisting(w, fi)
		}
		w.WriteHeader(http.StatusCreated)
		return
	}

	flags := uint32(windows.MOVEFILE_WRITE_THROUGH)
	if overwrite {
		flags |= windows.MOVEFILE_REPLACE_EXISTING
	}
	src, _ := windows.UTF16PtrFromString(part)
	dst, _ := windows.UTF16PtrFromString(target)
	if err := windows.MoveFileEx(src, dst, flags); err != nil {
		if errors.Is(err, windows.ERROR_ALREADY_EXISTS) || errors.Is(err, windows.ERROR_FILE_EXISTS) {
			writeErr(w, http.StatusConflict, protocol.CodeConflict, "Hedef zaten var")
			return
		}
		writeFsErr(w, fmt.Errorf("taşıma: %w", err))
		return
	}
	setAttrs(target, windows.FILE_ATTRIBUTE_NORMAL)
	if !modified.IsZero() {
		if err := os.Chtimes(target, modified, modified); err != nil {
			h.log.Warn("değişiklik zamanı yazılamadı", "path", target, "err", err)
		}
	}
	h.index.remove(part)
	w.WriteHeader(http.StatusCreated)
}

// describeExisting, çakışan dosyanın boyutunu ve zamanını bildirir: yedekleme aynı dosyayı yeniden
// göndermez, farklıysa başka ad seçer.
func describeExisting(w http.ResponseWriter, fi os.FileInfo) {
	if fi.Mode().IsRegular() {
		w.Header().Set("Existing-Size", strconv.FormatInt(fi.Size(), 10))
		w.Header().Set("Existing-Modified", strconv.FormatInt(fi.ModTime().UnixMilli(), 10))
	}
}

func setAttrs(p string, a uint32) {
	if u, err := windows.UTF16PtrFromString(p); err == nil {
		_ = windows.SetFileAttributes(u, a)
	}
}

// lowerTarget, .rcpart yolundan yükleme kilidinin anahtarını üretir.
func lowerTarget(part string) string { return strings.ToLower(strings.TrimSuffix(part, partSuffix)) }
