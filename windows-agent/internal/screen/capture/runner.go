package capture

import (
	"context"
	"errors"
	"io"
	"strings"
	"sync"
	"time"
)

var (
	// ErrNoEncoder: hiçbir kodlayıcı açılmadı.
	ErrNoEncoder = errors.New("capture: hiçbir kodlayıcı açılmadı")
	// ErrCapture: ekran yakalanamadı (ekran kapalı, ekran koruyucu, erişim kaybı). Kodlayıcı
	// sırası ilerlemez; çağıran bir süre sonra yeniden dener.
	ErrCapture = errors.New("capture: ekran yakalanamadı")
	// ErrExited: akış sürerken FFmpeg çıktı.
	ErrExited = errors.New("capture: FFmpeg çıktı")
	// ErrRestored: yedek yakalama sürerken ddagrab düzeldi; çağıran hemen yeniden başlatır.
	ErrRestored = errors.New("capture: hızlı yakalama yeniden açıldı")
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
	// OnFallback, yedek yakalamaya geçilince çağrılır (günlük). İsteğe bağlı.
	OnFallback func()

	// ProbeEvery: yedek yakalama sürerken ddagrab'ın yeniden denenme aralığı (0: 30 sn).
	ProbeEvery time.Duration

	mu       sync.Mutex
	lastGood string
	refused  int // art arda reddedilen ddagrab denemeleri
}

// gdiAfter: ddagrab art arda bu kadar reddedilince yedek yakalamaya geçilir. İlk redler çoğu kez
// kapalı ekrandandır; çağıran arada ekranı uyandırır.
const gdiAfter = 3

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
func (r *Runner) Run(ctx context.Context, src Source, q Quality, desktop string, out io.Writer) (string, error) {
	return r.RunNotify(ctx, src, q, desktop, out, nil)
}

// RunNotify, Run gibidir; ilk baytlar gelince started(kodlayıcı) bir kez çağrılır. ddagrab
// gdiAfter kez reddedildiyse gdigrab ile yakalar; ddagrab düzelince ErrRestored ile döner.
func (r *Runner) RunNotify(ctx context.Context, src Source, q Quality, desktop string, out io.Writer, started func(encoder string)) (string, error) {
	enc, err := r.try(ctx, Args, src, q, desktop, out, started)
	r.mu.Lock()
	if errors.Is(err, ErrCapture) {
		r.refused++
	} else {
		r.refused = 0
	}
	fallback := r.refused >= gdiAfter
	r.mu.Unlock()
	if !fallback || ctx.Err() != nil {
		return enc, err
	}
	if r.OnFallback != nil {
		r.OnFallback()
	}
	gctx, cancel := context.WithCancel(ctx)
	restored := make(chan bool, 1)
	go func() {
		ok := r.waitRestored(gctx, src, desktop)
		restored <- ok
		if ok {
			cancel()
		}
	}()
	enc, err = r.try(gctx, GDIArgs, src, q, desktop, out, started)
	cancel()
	if <-restored && ctx.Err() == nil {
		r.mu.Lock()
		r.refused = 0
		r.mu.Unlock()
		return enc, ErrRestored
	}
	return enc, err
}

// waitRestored, ddagrab yeniden çalışana kadar aralıklarla dener; ctx biterse false.
func (r *Runner) waitRestored(ctx context.Context, src Source, desktop string) bool {
	every := r.ProbeEvery
	if every <= 0 {
		every = 30 * time.Second
	}
	t := time.NewTicker(every)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return false
		case <-t.C:
		}
		p, err := r.Start(ctx, r.Exe, probeArgs(src), desktop)
		if err != nil {
			continue
		}
		_, _ = r.pump(ctx, p, io.Discard)
		if ctx.Err() == nil && strings.TrimSpace(p.Stderr()) == "" {
			return true
		}
	}
}

func (r *Runner) try(ctx context.Context, args func(string, Source, Quality) []string, src Source, q Quality, desktop string, out io.Writer, started func(encoder string)) (string, error) {
	for _, enc := range r.order() {
		if ctx.Err() != nil {
			return "", nil
		}
		p, err := r.Start(ctx, r.Exe, args(enc, src, q), desktop)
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
	for _, s := range []string{"ddagrab", "Desktop duplication", "AcquireNextFrame", "dxgi", "gdigrab"} {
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
