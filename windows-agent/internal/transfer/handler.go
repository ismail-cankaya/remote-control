// Package transfer, /files/download ve /files/upload uç noktalarını uygular
// (protocol/README.md §9, ADR-0022): Range/If-Range ile devam eden indirme ve
// .rcpart dosyasıyla devam ettirilebilir yükleme.
package transfer

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	iofs "io/fs"
	"log/slog"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/fsops"
	"remotecontrol/windows-agent/internal/protocol"
)

// Options, işleyicinin ayarlarıdır.
type Options struct {
	// MaxPerClient, aynı kumandadan eşzamanlı aktarım sınırı (0 → 4).
	MaxPerClient int
	// StaleAfter, dokunulmayan .rcpart dosyasının silinme süresi (0 → 24 sa).
	StaleAfter time.Duration
	// IndexPath, yarım yüklemelerin kalıcı kaydı (boşsa yalnız bellekte).
	IndexPath string
	// SameClientWait, aynı kumandanın aynı hedefe yeni HEAD/PUT'unun süren eski
	// yüklemenin bitmesini bekleme süresi (0 → 3 sn). Duraklat → hemen Devam et'te
	// eski PUT henüz kapanmamış olabilir. Başka kumanda beklemez.
	SameClientWait time.Duration
	Now            func() time.Time
	Log            *slog.Logger
}

// Handler, /files/ altındaki istekleri işler.
type Handler struct {
	fs   *fsops.FS
	auth func(token string) (clientID string, ok bool)
	opts Options
	log  *slog.Logger

	mu     sync.Mutex
	active map[string]int           // kumanda → süren aktarım
	busy   map[string]*activeUpload // küçük harfli hedef → süren yükleme
	index  *partIndex

	previewing chan struct{} // süren küçültme
}

// New bir işleyici oluşturur. auth, eşleştirme token'ını kumanda kimliğine
// çevirir; iptal edilen cihaz için false döner.
func New(fs *fsops.FS, auth func(string) (string, bool), o Options) *Handler {
	if o.MaxPerClient <= 0 {
		o.MaxPerClient = 4
	}
	if o.StaleAfter <= 0 {
		o.StaleAfter = 24 * time.Hour
	}
	if o.SameClientWait <= 0 {
		o.SameClientWait = 3 * time.Second
	}
	if o.Now == nil {
		o.Now = time.Now
	}
	log := o.Log
	if log == nil {
		log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	return &Handler{
		fs: fs, auth: auth, opts: o, log: log,
		active: map[string]int{}, busy: map[string]*activeUpload{},
		index:      loadIndex(o.IndexPath, log),
		previewing: make(chan struct{}, 1),
	}
}

func (h *Handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	rec := &recorder{ResponseWriter: w, status: http.StatusOK}
	client := ""
	defer func() {
		// Authorization başlığı asla loglanmaz.
		h.log.Info("aktarım", "method", r.Method, "endpoint", r.URL.Path,
			"path", logPath(r.URL.Query()), "client", client, "status", rec.status)
	}()

	tok, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if ok {
		client, ok = h.auth(tok)
	}
	if !ok || tok == "" {
		writeErr(rec, http.StatusUnauthorized, protocol.CodeUnauthorized, "Eşleşme gerekli")
		return
	}

	switch {
	case r.URL.Path == "/files/download" && r.Method == http.MethodGet:
		if !h.acquire(client) {
			writeErr(rec, http.StatusTooManyRequests, protocol.CodeUnavailable, "Aynı anda en fazla 4 aktarım")
			return
		}
		defer h.release(client)
		h.download(rec, r)
	case r.URL.Path == "/files/preview" && r.Method == http.MethodGet:
		if !h.acquire(client) {
			writeErr(rec, http.StatusTooManyRequests, protocol.CodeUnavailable, "Aynı anda en fazla 4 aktarım")
			return
		}
		defer h.release(client)
		h.preview(rec, r)
	case r.URL.Path == "/files/upload" && r.Method == http.MethodHead:
		h.uploadOffset(rec, r, client)
	case r.URL.Path == "/files/upload" && r.Method == http.MethodPut:
		if !h.acquire(client) {
			writeErr(rec, http.StatusTooManyRequests, protocol.CodeUnavailable, "Aynı anda en fazla 4 aktarım")
			return
		}
		defer h.release(client)
		h.upload(rec, r, client)
	case r.URL.Path == "/files/sync" && r.Method == http.MethodGet:
		h.syncList(rec, r)
	case r.URL.Path == "/files/sync" && r.Method == http.MethodDelete:
		h.syncDelete(rec, r)
	case r.URL.Path == "/files/sync/hash" && r.Method == http.MethodGet:
		h.syncHash(rec, r)
	case r.URL.Path == "/files/download" || r.URL.Path == "/files/preview" || strings.HasPrefix(r.URL.Path, "/files/sync") || r.URL.Path == "/files/upload":
		writeErr(rec, http.StatusMethodNotAllowed, protocol.CodeInvalidParams, "Desteklenmeyen yöntem")
	default:
		writeErr(rec, http.StatusNotFound, protocol.CodeNotFound, "Bilinmeyen uç nokta")
	}
}

func logPath(q url.Values) string {
	if q.Has("root") {
		return q.Get("root") + `\` + q.Get("rel")
	}
	return q.Get("path")
}

func (h *Handler) acquire(client string) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.active[client] >= h.opts.MaxPerClient {
		return false
	}
	h.active[client]++
	return true
}

func (h *Handler) release(client string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.active[client]--; h.active[client] <= 0 {
		delete(h.active, client)
	}
}

func (h *Handler) activeCount(client string) int {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.active[client]
}

// writeErr, §9'daki hata gövdesini yazar.
func writeErr(w http.ResponseWriter, status int, code, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]string{"code": code, "message": msg})
}

// writeFsErr, fsops ve işletim sistemi hatalarını HTTP yanıtına eşler.
func writeFsErr(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, fsops.ErrInvalidPath):
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz yol")
	case errors.Is(err, fsops.ErrForbidden):
		writeErr(w, http.StatusForbidden, protocol.CodePermissionDenied, "Bu konuma erişim yasak")
	case errors.Is(err, fsops.ErrAccessDenied), errors.Is(err, iofs.ErrPermission),
		errors.Is(err, windows.ERROR_SHARING_VIOLATION), errors.Is(err, windows.ERROR_LOCK_VIOLATION):
		writeErr(w, http.StatusForbidden, protocol.CodePermissionDenied, "Erişim reddedildi")
	case errors.Is(err, fsops.ErrNotFound), errors.Is(err, iofs.ErrNotExist):
		writeErr(w, http.StatusNotFound, protocol.CodeNotFound, "Bulunamadı")
	case errors.Is(err, fsops.ErrExists):
		writeErr(w, http.StatusConflict, protocol.CodeConflict, "Hedef zaten var")
	default:
		writeErr(w, http.StatusInternalServerError, protocol.CodeInternal, "Beklenmeyen hata")
	}
}

// recorder, log için yanıt durumunu kaydeder.
type recorder struct {
	http.ResponseWriter
	status int
	wrote  bool
}

func (r *recorder) WriteHeader(code int) {
	if !r.wrote {
		r.status, r.wrote = code, true
	}
	r.ResponseWriter.WriteHeader(code)
}

func (r *recorder) Write(b []byte) (int, error) {
	r.wrote = true
	return r.ResponseWriter.Write(b)
}

func (r *recorder) Unwrap() http.ResponseWriter { return r.ResponseWriter }

// activeUpload, bir hedefe süren yüklemedir; done yükleme bitince kapanır.
type activeUpload struct {
	owner string
	done  chan struct{}
}

// waitFree, hedefte süren yükleme yoksa ya da aynı kumandanınki SameClientWait
// içinde biterse true döner; claim true ise hedefi client adına ayırır. Başka
// kumandanın yüklemesi sürüyorsa beklemeden false döner.
func (h *Handler) waitFree(ctx context.Context, key, client string, claim bool) bool {
	timer := time.NewTimer(h.opts.SameClientWait)
	defer timer.Stop()
	for {
		h.mu.Lock()
		u := h.busy[key]
		if u == nil {
			if claim {
				h.busy[key] = &activeUpload{owner: client, done: make(chan struct{})}
			}
			h.mu.Unlock()
			return true
		}
		h.mu.Unlock()
		if u.owner != client {
			return false
		}
		select {
		case <-u.done:
		case <-timer.C:
			return false
		case <-ctx.Done():
			return false
		}
	}
}

// free, claim'le ayrılan hedefi bırakır ve bekleyenleri uyandırır.
func (h *Handler) free(key string) {
	h.mu.Lock()
	u := h.busy[key]
	delete(h.busy, key)
	h.mu.Unlock()
	if u != nil {
		close(u.done)
	}
}

// isBusy, hedefte süren yükleme var mı (temizlik için).
func (h *Handler) isBusy(key string) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.busy[key] != nil
}
