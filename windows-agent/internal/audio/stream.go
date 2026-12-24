// Package audio, bilgisayarda çalan sesi kumandaya akışla verir: GET /audio/stream
// (protocol/README.md §12, ADR-0047).
package audio

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

const (
	rate = 48000
	// silence, ses yokken bağlantının yaşadığını gösteren kısa sessizliktir (20 ms).
	silenceFrames = rate / 50
	writeTimeout  = 5 * time.Second
	// grantKeep, PC'de verilen iznin yayın bittikten sonra geçerli kaldığı süredir: kopan
	// bağlantı yeniden kurulurken soru yinelenmez.
	grantKeep = 2 * time.Minute
	// denyKeep, reddedilen kumandanın yeniden soramayacağı süredir.
	denyKeep    = 30 * time.Second
	confirmWait = 65 * time.Second
	maxStreams  = 3
	pausedPoll  = 250 * time.Millisecond
)

// Caller oturum yardımcısıdır.
type Caller interface {
	Call(ctx context.Context, method string, params any) (json.RawMessage, error)
}

// Options, işleyicinin bağımlılıklarıdır.
type Options struct {
	// Auth eşleştirme token'ını kumanda kimliğine ve adına çevirir.
	Auth func(token string) (clientID, name string, ok bool)
	// Helper oturum yoksa nil döner.
	Helper func() Caller
	// Allowed, "sormadan dinlenebilir" ayarıdır (varsayılan kapalı).
	Allowed func() bool
	// Paused, görüşme sürerken sesin yerine sessizlik gönderir: hoparlördeki yönetici sesi geri
	// dönmesin. nil olabilir.
	Paused func() bool
	Now    func() time.Time
	Log    *slog.Logger
}

// Handler /audio/ altındaki istekleri işler.
type Handler struct {
	o Options

	mu      sync.Mutex
	streams map[string]*stream // kumanda → süren yayın
	granted map[string]time.Time
	denied  map[string]time.Time
	asking  bool
}

type stream struct {
	cancel context.CancelFunc
	name   string
}

// New işleyici kurar.
func New(o Options) *Handler {
	if o.Now == nil {
		o.Now = time.Now
	}
	return &Handler{o: o, streams: map[string]*stream{}, granted: map[string]time.Time{}, denied: map[string]time.Time{}}
}

func writeErr(w http.ResponseWriter, status int, code, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]string{"code": code, "message": msg})
}

func (h *Handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	tok, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	var client, name string
	if ok && tok != "" {
		client, name, ok = h.o.Auth(tok)
	}
	if !ok || tok == "" {
		writeErr(w, http.StatusUnauthorized, protocol.CodeUnauthorized, "Eşleşme gerekli")
		return
	}
	if r.URL.Path != "/audio/stream" {
		writeErr(w, http.StatusNotFound, protocol.CodeNotFound, "Bilinmeyen uç nokta")
		return
	}
	if r.Method != http.MethodGet {
		writeErr(w, http.StatusMethodNotAllowed, protocol.CodeInvalidParams, "Desteklenmeyen yöntem")
		return
	}
	low := false
	switch r.URL.Query().Get("quality") {
	case "", "high":
	case "low":
		low = true
	default:
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "quality high ya da low olmalı")
		return
	}
	helper := h.o.Helper()
	if helper == nil {
		writeErr(w, http.StatusServiceUnavailable, protocol.CodeUnavailable, "Kullanıcı oturumu açık değil")
		return
	}
	asked, msg := h.permit(r.Context(), helper, client, name)
	if msg != "" {
		writeErr(w, http.StatusForbidden, protocol.CodePermissionDenied, msg)
		return
	}
	h.serve(w, r, helper, client, name, tok, low, asked)
}

// permit izni denetler: ayar açıksa ya da az önce izin verildiyse sormaz. İzin yoksa nedenini döner.
func (h *Handler) permit(ctx context.Context, helper Caller, client, name string) (asked bool, denied string) {
	if h.o.Allowed() {
		return false, ""
	}
	now := h.o.Now()
	h.mu.Lock()
	switch {
	case now.Before(h.granted[client]) || h.streams[client] != nil:
		h.mu.Unlock()
		return true, ""
	case now.Before(h.denied[client]):
		h.mu.Unlock()
		return false, "Bilgisayarda izin verilmedi; biraz sonra yeniden deneyin"
	case h.asking:
		h.mu.Unlock()
		return false, "Bilgisayarda başka bir izin sorusu açık"
	}
	h.asking = true
	h.mu.Unlock()
	h.o.Log.Info("PC sesi için izin soruluyor", "by", name)

	// Kumanda vazgeçse de soru PC'de açık kalır; yanıtı beklenir ki ikinci soru üst üste binmesin.
	cctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), confirmWait)
	defer cancel()
	raw, err := helper.Call(cctx, "audio.confirm", map[string]string{"viewer": name})
	var res struct {
		Approved bool `json:"approved"`
	}
	if err == nil {
		err = json.Unmarshal(raw, &res)
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	h.asking = false
	switch now := h.o.Now(); {
	case err != nil:
		h.o.Log.Warn("izin sorusu gösterilemedi", "err", err)
		return false, "Bilgisayarda soru gösterilemedi"
	case !res.Approved:
		h.denied[client] = now.Add(denyKeep)
		return false, "Bilgisayarda izin verilmedi"
	default:
		h.granted[client] = now.Add(grantKeep)
		return true, ""
	}
}

// begin yayını kaydeder; aynı kumandanın eskisini bitirir.
func (h *Handler) begin(client, name string, cancel context.CancelFunc) (*stream, bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if old := h.streams[client]; old != nil {
		old.cancel()
	} else if len(h.streams) >= maxStreams {
		return nil, false
	}
	s := &stream{cancel: cancel, name: name}
	h.streams[client] = s
	return s, true
}

// end yayını siler ve kalan yayınların adlarını döner.
func (h *Handler) end(client string, s *stream, asked bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.streams[client] == s {
		delete(h.streams, client)
		if asked {
			h.granted[client] = h.o.Now().Add(grantKeep)
		}
	}
}

func (h *Handler) indicate(helper Caller) {
	h.mu.Lock()
	var names []string
	for _, s := range h.streams {
		names = append(names, s.name)
	}
	h.mu.Unlock()
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	if _, err := helper.Call(ctx, "audio.indicator", map[string]any{"active": len(names) > 0, "viewer": strings.Join(names, ", ")}); err != nil {
		h.o.Log.Warn("ses göstergesi güncellenemedi", "err", err)
	}
}

var errRevoked = errors.New("audio: izin kalktı")

func (h *Handler) serve(w http.ResponseWriter, r *http.Request, helper Caller, client, name, tok string, low, asked bool) {
	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	s, ok := h.begin(client, name, cancel)
	if !ok {
		writeErr(w, http.StatusTooManyRequests, protocol.CodeUnavailable, "Bilgisayarın sesi en çok 3 cihazda dinlenebilir")
		return
	}
	h.indicate(helper)
	defer func() {
		h.end(client, s, asked)
		h.indicate(helper)
	}()

	hd := w.Header()
	hd.Set("Cache-Control", "no-store")
	hd.Set("Content-Type", "application/octet-stream")
	if low {
		hd.Set("Audio-Format", "s16le;rate=24000;channels=1")
	} else {
		hd.Set("Audio-Format", "s16le;rate=48000;channels=2")
	}
	rc := http.NewResponseController(w)
	send := func(p []byte) error {
		if low {
			p = Downmix(p)
		}
		_ = rc.SetWriteDeadline(time.Now().Add(writeTimeout))
		if _, err := w.Write(p); err != nil {
			return err
		}
		return rc.Flush()
	}
	h.o.Log.Info("PC sesi yayını başladı", "by", name, "low", low)
	err := h.pump(ctx, helper, tok, asked, send)
	h.o.Log.Info("PC sesi yayını bitti", "by", name, "err", err)
}

func (h *Handler) pump(ctx context.Context, helper Caller, tok string, asked bool, send func([]byte) error) error {
	silence := make([]byte, silenceFrames*4)
	if err := send(silence); err != nil { // başlıklar hemen gitsin
		return err
	}
	var after uint64
	checked := time.Now()
	for {
		if time.Since(checked) >= time.Second {
			checked = time.Now()
			// Eşleştirme iptal edildi ya da ayar kapatıldı (soruyla verilen izin yayın boyunca geçerlidir).
			if _, _, ok := h.o.Auth(tok); !ok || !asked && !h.o.Allowed() {
				return errRevoked
			}
		}
		if h.o.Paused != nil && h.o.Paused() {
			after = 0 // sürünce biriken değil, o anki ses gelsin
			if err := send(silence); err != nil {
				return err
			}
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(pausedPoll):
			}
			continue
		}
		raw, err := helper.Call(ctx, "audio.read", map[string]uint64{"after": after})
		if err != nil {
			return err
		}
		var res struct {
			Data []byte `json:"data"`
			Next uint64 `json:"next"`
		}
		if err := json.Unmarshal(raw, &res); err != nil {
			return err
		}
		after = res.Next
		if len(res.Data) == 0 {
			res.Data = silence
		}
		if err := send(res.Data); err != nil {
			return err
		}
	}
}

// Downmix 48 kHz iki kanalı 24 kHz tek kanala indirir (iki karenin dört örneğinin ortalaması).
func Downmix(p []byte) []byte {
	out := make([]byte, 0, len(p)/4)
	for ; len(p) >= 8; p = p[8:] {
		sum := 0
		for i := 0; i < 8; i += 2 {
			sum += int(int16(binary.LittleEndian.Uint16(p[i:])))
		}
		out = binary.LittleEndian.AppendUint16(out, uint16(int16(sum/4)))
	}
	return out
}
