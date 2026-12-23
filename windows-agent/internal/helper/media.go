package helper

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/draw"
	"image/jpeg"
	_ "image/png"
	"log/slog"
	"strings"
	"sync"
	"time"
	"unicode"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

const (
	// maxMediaText, tek bir medya alanının (ad, sanatçı, albüm) en uzun hâlidir.
	maxMediaText = 300
	// maxArtSource, oynatıcıdan okunan kapağın üst sınırıdır; büyüğü yok sayılır.
	maxArtSource = 8 << 20
	// maxArtPixels, çözülecek kapağın en fazla pikselidir (küçük dosyada dev görsel).
	maxArtPixels = 10_000_000
	artSide      = 400
	maxArtBytes  = 256 << 10
	// Kapak çoğu oynatıcıda addan sonra gelir: yeni parçada bir süre her okumada, sonra seyrek
	// yeniden okunur.
	artSettle  = 10 * time.Second
	artRefresh = 30 * time.Second
	// mediaTimeout, servisin 5 saniyelik çağrı sınırından kısadır: vazgeçilen komut sonradan
	// çalışmaz (başlamış işlem en çok mediaAsyncTimeout sürer).
	mediaTimeout = 3 * time.Second
)

var (
	ErrNoMedia      = errors.New("helper: çalan medya yok")
	ErrMediaRefused = errors.New("helper: oynatıcı işlemi yapmadı")
)

// MediaControls, oynatıcının o an kabul ettiği işlemlerdir.
type MediaControls struct {
	Play     bool `json:"play"`
	Pause    bool `json:"pause"`
	Next     bool `json:"next"`
	Previous bool `json:"previous"`
	Seek     bool `json:"seek"`
}

// MediaInfo, Windows'un etkin medya oturumudur (ADR-0059).
type MediaInfo struct {
	App      string
	Title    string
	Artist   string
	Album    string
	Status   string // playing | paused | stopped
	Position time.Duration
	Duration time.Duration // 0: bilinmiyor
	Controls MediaControls
}

// MediaOps, işletim sisteminin medya oturumlarıdır. ctx bitince beklenmez; henüz başlamamış iş
// artık yapılmaz.
type MediaOps interface {
	// Now etkin oturumu okur; yoksa ErrNoMedia.
	Now(ctx context.Context) (MediaInfo, error)
	// Art kapağın ham baytlarını ve ait olduğu parçayı okur; kapak yoksa nil. Oynatıcı takılırsa
	// uzun sürebilir, Now ve Control bundan etkilenmez.
	Art() (MediaInfo, []byte, error)
	// Control: play | pause | next | previous | seek. Oynatıcı reddederse ErrMediaRefused.
	Control(ctx context.Context, action string, position time.Duration) error
}

type mediaState struct {
	Active     bool           `json:"active"`
	Title      string         `json:"title,omitempty"`
	Artist     string         `json:"artist,omitempty"`
	Album      string         `json:"album,omitempty"`
	Status     string         `json:"status,omitempty"`
	PositionMs int64          `json:"positionMs"`
	DurationMs int64          `json:"durationMs"`
	Controls   *MediaControls `json:"controls,omitempty"`
	Art        string         `json:"art,omitempty"`
}

// mediaHub kapağı küçültülmüş hâliyle bellekte tutar: yalnız son parçanınki, diske yazılmaz.
// Kapak arka planda okunur ve sonraki media.get'te görünür. mu, sistem çağrısı sürerken tutulmaz.
type mediaHub struct {
	ops MediaOps
	now func() time.Time

	mu      sync.Mutex
	failing bool // son okuma başarısızdı (günlüğe bir kez yazılır)
	track   string
	since   time.Time // parçanın ilk görüldüğü an
	readAt  time.Time // kapağın son okunduğu an
	reading bool
	rawSum  [32]byte
	artID   string
	art     []byte
}

// WithMedia `media.*` metotlarını işler, diğerlerini next'e bırakır. Parça adı günlüğe yazılmaz.
func WithMedia(ops MediaOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	h := &mediaHub{ops: ops, now: time.Now}
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch method {
		case "media.get", "media.control":
			var cancel context.CancelFunc
			ctx, cancel = context.WithTimeout(ctx, mediaTimeout)
			defer cancel()
			if method == "media.control" {
				return h.control(ctx, log, params)
			}
			s, err := h.get(ctx, log)
			if err != nil {
				return nil, unavailable("Çalan medya okunamadı")
			}
			return s, nil
		case "media.art":
			return h.artwork(params)
		}
		return next(ctx, method, params)
	}
}

func trackKey(i MediaInfo) string {
	return strings.Join([]string{i.App, i.Title, i.Artist, i.Album}, "\x00")
}

func (h *mediaHub) get(ctx context.Context, log *slog.Logger) (mediaState, error) {
	info, err := h.ops.Now(ctx)
	h.mu.Lock()
	defer h.mu.Unlock()
	if errors.Is(err, ErrNoMedia) {
		h.failing, h.track = false, ""
		h.dropArt()
		return mediaState{}, nil
	}
	if err != nil {
		if !h.failing {
			log.Warn("medya oturumu okunamadı", "err", err)
		}
		h.failing = true
		return mediaState{}, err
	}
	h.failing = false
	now := h.now()
	if track := trackKey(info); track != h.track {
		h.track, h.since, h.readAt = track, now, time.Time{}
		h.dropArt()
	}
	if !h.reading && (now.Sub(h.since) < artSettle || now.Sub(h.readAt) >= artRefresh) {
		h.reading, h.readAt = true, now
		go h.loadArt()
	}
	c := info.Controls
	return mediaState{
		Active: true, Title: clipText(info.Title), Artist: clipText(info.Artist), Album: clipText(info.Album),
		Status: info.Status, PositionMs: info.Position.Milliseconds(), DurationMs: info.Duration.Milliseconds(),
		Controls: &c, Art: h.artID,
	}, nil
}

func (h *mediaHub) dropArt() { h.rawSum, h.artID, h.art = [32]byte{}, "", nil }

// loadArt aynı baytları yeniden çözmez. Okuma hatasında eldeki kapak kalır.
func (h *mediaHub) loadArt() {
	info, raw, err := h.ops.Art()
	sum := sha256.Sum256(raw)
	h.mu.Lock()
	same := sum == h.rawSum
	h.mu.Unlock()
	var small []byte
	if err == nil && len(raw) > 0 && !same {
		small, _ = shrinkArt(raw) // çözülemeyen kapak yok sayılır
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	h.reading = false
	if err != nil || trackKey(info) != h.track || sum == h.rawSum {
		return
	}
	h.dropArt()
	if len(raw) == 0 {
		return
	}
	h.rawSum = sum
	if small != nil {
		h.art, h.artID = small, hex.EncodeToString(sum[:8])
	}
}

func (h *mediaHub) artwork(params json.RawMessage) (any, *protocol.Error) {
	var p struct {
		ID string `json:"id"`
	}
	if json.Unmarshal(params, &p) != nil || p.ID == "" {
		return nil, invalid("id gerekli")
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	if p.ID != h.artID {
		return nil, &protocol.Error{Code: protocol.CodeNotFound, Message: "Kapak değişti"}
	}
	return map[string]any{"id": h.artID, "data": h.art}, nil // []byte → base64
}

func (h *mediaHub) control(ctx context.Context, log *slog.Logger, params json.RawMessage) (any, *protocol.Error) {
	var p struct {
		Action     string `json:"action"`
		PositionMs *int64 `json:"positionMs"`
	}
	if json.Unmarshal(params, &p) != nil {
		return nil, invalid("action metin, positionMs tam sayı olmalı")
	}
	var pos time.Duration
	switch p.Action {
	case "play", "pause", "next", "previous":
	case "seek":
		// Üst sınır, süreye çevrilince taşmayı önler; gerçek sınırı oynatıcı bilir.
		if p.PositionMs == nil || *p.PositionMs < 0 || *p.PositionMs > (1000*time.Hour).Milliseconds() {
			return nil, invalid("positionMs geçersiz")
		}
		pos = time.Duration(*p.PositionMs) * time.Millisecond
	default:
		return nil, invalid("Bilinmeyen medya işlemi")
	}
	switch err := h.ops.Control(ctx, p.Action, pos); {
	case err == nil:
		return struct{}{}, nil
	case errors.Is(err, ErrNoMedia):
		return nil, &protocol.Error{Code: protocol.CodeNotFound, Message: "Bilgisayarda çalan medya yok"}
	case errors.Is(err, ErrMediaRefused):
		return nil, unavailable("Oynatıcı bu işlemi yapmadı")
	default:
		log.Warn("medya denetlenemedi", "action", p.Action, "err", err)
		return nil, unavailable("Medya denetlenemedi")
	}
}

func clipText(s string) string {
	// Satır sonu ve yazı yönü karakterleri kartın düzenini bozabilir.
	s = strings.TrimSpace(strings.Map(func(r rune) rune {
		if unicode.IsControl(r) || unicode.Is(unicode.Bidi_Control, r) {
			return ' '
		}
		return r
	}, s))
	if r := []rune(s); len(r) > maxMediaText {
		return string(r[:maxMediaText])
	}
	return s
}

// livePosition, oynatıcının son bildirdiği konumu şimdiye taşır: çoğu oynatıcı konumu yalnız
// oynatma değişince bildirir.
func livePosition(pos, dur time.Duration, updated, now time.Time, rate float64, playing bool) time.Duration {
	if playing && rate > 0 && updated.Year() > 2000 && now.After(updated) {
		pos += time.Duration(float64(now.Sub(updated)) * rate)
	}
	if dur > 0 && pos > dur {
		pos = dur
	}
	return max(0, pos)
}

// shrinkArt kapağı en çok artSide kenarlı JPEG'e çevirir.
func shrinkArt(raw []byte) ([]byte, error) {
	cfg, _, err := image.DecodeConfig(bytes.NewReader(raw))
	if err != nil {
		return nil, err
	}
	if cfg.Width <= 0 || cfg.Height <= 0 || cfg.Width > maxArtPixels/cfg.Height {
		return nil, errors.New("kapak boyutu geçersiz")
	}
	src, _, err := image.Decode(bytes.NewReader(raw))
	if err != nil {
		return nil, err
	}
	var out bytes.Buffer
	if err := jpeg.Encode(&out, scaleDown(src, artSide), &jpeg.Options{Quality: 85}); err != nil {
		return nil, err
	}
	if out.Len() > maxArtBytes {
		return nil, errors.New("kapak çok büyük")
	}
	return out.Bytes(), nil
}

// scaleDown uzun kenarı side'a indirir (alan ortalaması), saydamlığı siyah üstüne basar.
func scaleDown(src image.Image, side int) image.Image {
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	dw, dh := w, h
	if m := max(w, h); m > side {
		dw, dh = max(1, w*side/m), max(1, h*side/m)
	}
	full := image.NewRGBA(image.Rect(0, 0, w, h)) // piksel piksel src.At'tan çok daha hızlı
	draw.Draw(full, full.Bounds(), src, b.Min, draw.Src)
	dst := image.NewRGBA(image.Rect(0, 0, dw, dh))
	for y := range dh {
		y0, y1 := y*h/dh, max(y*h/dh+1, (y+1)*h/dh)
		for x := range dw {
			x0, x1 := x*w/dw, max(x*w/dw+1, (x+1)*w/dw)
			var r, g, bl, n uint32
			for sy := y0; sy < y1; sy++ {
				for sx := x0; sx < x1; sx++ {
					p := full.Pix[sy*full.Stride+sx*4:]
					r, g, bl, n = r+uint32(p[0]), g+uint32(p[1]), bl+uint32(p[2]), n+1
				}
			}
			dst.SetRGBA(x, y, color.RGBA{uint8(r / n), uint8(g / n), uint8(bl / n), 255})
		}
	}
	return dst
}
