package helper

import (
	"context"
	"encoding/json"
	"log/slog"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// PC sesinin biçimi: 48 kHz, 16 bit, iki kanal (ADR-0047).
const (
	AudioRate       = 48000
	AudioFrameBytes = 4
	audioBytesPerMs = AudioRate * AudioFrameBytes / 1000
)

const (
	// audioKeep, okuyucu geciktiğinde bellekte tutulan sestir; daha eskisi atlanır.
	audioKeep = 500 * audioBytesPerMs
	// audioReadWait, ses yokken `audio.read`in yanıtlanacağı süredir.
	audioReadWait = time.Second
	// audioIdle boyunca okuyan olmazsa yakalama durur.
	audioIdle = 3 * time.Second
)

// AudioSource varsayılan çıkışın sesini yakalar; ctx bitene ya da hata olana dek emit çağırır.
type AudioSource func(ctx context.Context, emit func(pcm []byte)) error

// audioBuffer yakalanan sesin son kısmıdır; konumlar başlangıçtan beri bayttır.
type audioBuffer struct {
	src AudioSource
	log *slog.Logger

	mu       sync.Mutex
	data     []byte
	end      uint64 // data'nın sonunun konumu
	changed  chan struct{}
	running  bool
	lastRead time.Time
	err      error
}

func newAudioBuffer(src AudioSource, log *slog.Logger) *audioBuffer {
	// Konum 0 "baştan değil, şimdiden" demektir.
	return &audioBuffer{src: src, log: log, end: AudioFrameBytes, changed: make(chan struct{})}
}

func (b *audioBuffer) emit(p []byte) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.data = append(b.data, p...)
	b.end += uint64(len(p))
	if n := len(b.data) - audioKeep; n > 0 {
		b.data = append([]byte(nil), b.data[n:]...)
	}
	b.wake()
}

func (b *audioBuffer) wake() {
	close(b.changed)
	b.changed = make(chan struct{})
}

// start yakalamayı (çalışmıyorsa) başlatır; b.mu tutulur.
func (b *audioBuffer) start() {
	if b.running {
		return
	}
	b.running, b.err, b.data = true, nil, nil
	ctx, cancel := context.WithCancel(context.Background())
	go func() { // okuyan kalmayınca durdur
		t := time.NewTicker(audioIdle / 3)
		defer t.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-t.C:
				b.mu.Lock()
				idle := time.Since(b.lastRead) > audioIdle
				b.mu.Unlock()
				if idle {
					cancel()
				}
			}
		}
	}()
	go func() {
		defer cancel()
		err := b.src(ctx, b.emit)
		b.mu.Lock()
		defer b.mu.Unlock()
		b.running = false
		if ctx.Err() == nil {
			b.err = err
			b.log.Warn("PC sesi yakalanamadı", "err", err)
		}
		b.wake()
	}()
}

// read, after konumundan sonrasını döner; yoksa en çok audioReadWait bekler (sonra boş).
func (b *audioBuffer) read(ctx context.Context, after uint64) ([]byte, uint64, error) {
	ctx, cancel := context.WithTimeout(ctx, audioReadWait)
	defer cancel()
	b.mu.Lock()
	b.lastRead = time.Now()
	b.start()
	if after == 0 || after > b.end {
		after = b.end
	}
	for {
		if b.end > after {
			from := uint64(0)
			if n := uint64(len(b.data)); b.end-after < n {
				from = n - (b.end - after)
			}
			out, end := append([]byte(nil), b.data[from:]...), b.end
			b.mu.Unlock()
			return out, end, nil
		}
		if b.err != nil {
			err := b.err
			b.mu.Unlock()
			return nil, after, err
		}
		ch := b.changed
		b.mu.Unlock()
		select {
		case <-ctx.Done():
			return nil, after, nil
		case <-ch:
		}
		b.mu.Lock()
		b.lastRead = time.Now()
	}
}

// AudioOps, PC sesinin izin sorusu ve göstergesidir.
type AudioOps interface {
	// ConfirmAudio PC'de dinleme izni sorar.
	ConfirmAudio(viewer string, timeout time.Duration) (approved, timedOut bool, err error)
	// AudioIndicator dinleme sürerken görünen göstergeyi açar/kapatır.
	AudioIndicator(active bool, viewer string) error
}

// WithAudioStream `audio.read`, `audio.confirm` ve `audio.indicator` metotlarını işler,
// diğerlerini next'e bırakır.
func WithAudioStream(ops AudioOps, src AudioSource, log *slog.Logger, next ipc.Handler) ipc.Handler {
	buf := newAudioBuffer(src, log)
	viewerOf := func(params json.RawMessage) (active bool, viewer string, after uint64, perr *protocol.Error) {
		var p struct {
			Active bool   `json:"active"`
			Viewer string `json:"viewer"`
			After  uint64 `json:"after"`
		}
		if json.Unmarshal(params, &p) != nil {
			return false, "", 0, invalid("Geçersiz parametre")
		}
		if r := []rune(p.Viewer); len(r) > 64 {
			p.Viewer = string(r[:64])
		}
		return p.Active, p.Viewer, p.After, nil
	}
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch strings.TrimPrefix(method, "audio.") {
		case "read", "confirm", "indicator":
		default:
			return next(ctx, method, params)
		}
		active, viewer, after, perr := viewerOf(params)
		if perr != nil {
			return nil, perr
		}
		switch method {
		case "audio.read":
			data, end, err := buf.read(ctx, after)
			if err != nil {
				return nil, unavailable("PC'nin sesi alınamadı")
			}
			return map[string]any{"data": data, "next": end}, nil
		case "audio.confirm":
			ok, timedOut, err := ops.ConfirmAudio(viewer, ConfirmTimeout)
			switch {
			case err != nil:
				return nil, unavailable("Soru gösterilemedi")
			case ok:
				return confirmResult{Approved: true}, nil
			case timedOut:
				return confirmResult{Reason: "timeout"}, nil
			}
			return confirmResult{Reason: "rejected"}, nil
		case "audio.indicator":
			if err := ops.AudioIndicator(active, viewer); err != nil {
				return nil, unavailable("Gösterge gösterilemedi")
			}
			return struct{}{}, nil
		}
		return next(ctx, method, params)
	}
}
