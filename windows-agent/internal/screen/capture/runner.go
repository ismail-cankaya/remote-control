package capture

import (
	"context"
	"errors"
	"io"
	"strings"
	"sync"
)

var (
	// ErrNoEncoder: hiçbir kodlayıcı açılmadı.
	ErrNoEncoder = errors.New("capture: hiçbir kodlayıcı açılmadı")
	// ErrCapture: ekran yakalanamadı (ekran kapalı, ekran koruyucu, erişim kaybı). Kodlayıcı
	// sırası ilerlemez; çağıran bir süre sonra yeniden dener.
	ErrCapture = errors.New("capture: ekran yakalanamadı")
	// ErrExited: akış sürerken FFmpeg çıktı.
	ErrExited = errors.New("capture: FFmpeg çıktı")
)

// Proc, başlatılmış FFmpeg sürecidir.
type Proc interface {
	Stdout() io.Reader
	// Stderr, standart hatanın ilk 4 KiB'ıdır; süreç çıktıktan sonra tamdır.
	Stderr() string
	Wait() error
	Kill() error
}

// Starter süreci başlatır. desktop boşsa `winsta0\default`.
type Starter func(ctx context.Context, exe string, args []string, desktop string) (Proc, error)

// EncoderFailed, `encoderFailed` olayının verisidir.
type EncoderFailed struct {
	Encoder string `json:"encoder"`
	Message string `json:"message"`
}

// Runner, kodlayıcıları sırayla deneyerek yakalamayı çalıştırır.
type Runner struct {
	Exe     string
	Start   Starter
	OnEvent func(name string, data any)

	mu       sync.Mutex
	lastGood string
}

func (r *Runner) order() []string {
	r.mu.Lock()
	last := r.lastGood
	r.mu.Unlock()
	if last == "" {
		return EncoderOrder
	}
	out := []string{last}
	for _, e := range EncoderOrder {
		if e != last {
			out = append(out, e)
		}
	}
	return out
}

// Run, ctx bitene ya da süreç çıkana kadar H.264 baytlarını out'a yazar. Bayt yazmadan çıkan
// kodlayıcı için `encoderFailed` olayı verilir ve sıradakine geçilir. ctx bitince süreç
// öldürülüp beklenir ve hata nil döner.
func (r *Runner) Run(ctx context.Context, monitor int, q Quality, desktop string, out io.Writer) (string, error) {
	return r.RunNotify(ctx, monitor, q, desktop, out, nil)
}

// RunNotify, Run gibidir; ilk baytlar gelince started(kodlayıcı) bir kez çağrılır.
func (r *Runner) RunNotify(ctx context.Context, monitor int, q Quality, desktop string, out io.Writer, started func(encoder string)) (string, error) {
	for _, enc := range r.order() {
		if ctx.Err() != nil {
			return "", nil
		}
		p, err := r.Start(ctx, r.Exe, Args(enc, monitor, q), desktop)
		if err != nil {
			r.event(EncoderFailed{Encoder: enc, Message: err.Error()})
			continue
		}
		w := out
		if started != nil {
			w = &firstWrite{w: out, fn: func() { started(enc) }}
		}
		flowing, err := r.pump(ctx, p, w)
		if flowing {
			r.mu.Lock()
			r.lastGood = enc
			r.mu.Unlock()
			return enc, err
		}
		if ctx.Err() != nil {
			return "", nil
		}
		msg := p.Stderr()
		if isCaptureError(msg) {
			return "", ErrCapture
		}
		r.event(EncoderFailed{Encoder: enc, Message: firstLine(msg)})
	}
	return "", ErrNoEncoder
}

func (r *Runner) event(d EncoderFailed) {
	if r.OnEvent != nil {
		r.OnEvent("encoderFailed", d)
	}
}

// pump stdout'u kopyalar; ilk bayt geldiyse started true. ctx bitince süreci öldürür.
func (r *Runner) pump(ctx context.Context, p Proc, out io.Writer) (started bool, err error) {
	stop := make(chan struct{})
	killed := make(chan struct{})
	go func() {
		select {
		case <-ctx.Done():
			_ = p.Kill()
		case <-stop:
		}
		close(killed)
	}()
	buf := make([]byte, 64*1024)
	src := p.Stdout()
	var werr error
	for {
		n, rerr := src.Read(buf)
		if n > 0 {
			started = true
			if werr == nil {
				if _, werr = out.Write(buf[:n]); werr != nil {
					_ = p.Kill()
				}
			}
		}
		if rerr != nil {
			break
		}
	}
	_ = p.Wait()
	close(stop)
	<-killed
	switch {
	case ctx.Err() != nil:
		return started, nil
	case werr != nil:
		return started, werr
	case started:
		return true, ErrExited
	}
	return false, nil
}

// firstWrite, ilk Write'ta fn'i bir kez çağırır.
type firstWrite struct {
	w    io.Writer
	fn   func()
	once sync.Once
}

func (f *firstWrite) Write(p []byte) (int, error) {
	f.once.Do(f.fn)
	return f.w.Write(p)
}

// isCaptureError, FFmpeg hatasının yakalamadan (ddagrab/DXGI) mi geldiğini söyler.
func isCaptureError(stderr string) bool {
	for _, s := range []string{"ddagrab", "Desktop duplication", "AcquireNextFrame", "dxgi"} {
		if strings.Contains(stderr, s) {
			return true
		}
	}
	return false
}

func firstLine(s string) string {
	s = strings.TrimSpace(s)
	if i := strings.IndexByte(s, '\n'); i >= 0 {
		s = s[:i]
	}
	if len(s) > 300 {
		s = s[:300]
	}
	return s
}
