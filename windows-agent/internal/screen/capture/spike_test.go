//go:build spike

package capture

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"
)

// TestSpikeWindowsStarter: gerçek FFmpeg, ekran yerine sentetik görüntü; Runner + WindowsStarter.
func TestSpikeWindowsStarter(t *testing.T) {
	exe, _ := filepath.Abs("../../../bin/ffmpeg.exe")
	if _, err := os.Stat(exe); err != nil {
		t.Skip("ffmpeg.exe yok")
	}
	start := WindowsStarter(nil)
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	p, err := start(ctx, exe, []string{"-hide_banner", "-nostdin", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=30", "-t", "1", "-c:v", "h264_mf", "-hw_encoding", "0", "-pix_fmt", "nv12", "-f", "h264", "-"}, "")
	if err != nil {
		t.Fatal(err)
	}
	n := 0
	buf := make([]byte, 4096)
	for {
		k, err := p.Stdout().Read(buf)
		n += k
		if err != nil {
			break
		}
	}
	if err := p.Wait(); err != nil {
		t.Fatal(err)
	}
	t.Logf("%d bayt, stderr=%q", n, p.Stderr())
	if n == 0 {
		t.Fatal("çıktı yok")
	}
	// Başarısız komut: stderr gelmeli.
	p2, err := start(context.Background(), exe, []string{"-hide_banner", "-nostdin", "-loglevel", "error", "-f", "lavfi", "-i", "ddagrab=output_idx=9", "-f", "null", "-"}, "")
	if err != nil {
		t.Fatal(err)
	}
	_ = p2.Wait()
	t.Logf("stderr: %q", p2.Stderr())
	if p2.Stderr() == "" {
		t.Fatal("stderr boş")
	}
}

// TestSpikeFallback: gerçek ekranda yedek yakalama ve hızlı yakalamaya dönüş; görüntü atılır.
// Ekran kapalıyken çalıştırılır (RC_FFMPEG: ffmpeg.exe yolu); test sürerken ekran uyandırılınca
// hızlı yakalamaya dönmelidir.
func TestSpikeFallback(t *testing.T) {
	exe := os.Getenv("RC_FFMPEG")
	if exe == "" {
		t.Skip("RC_FFMPEG yok")
	}
	began := time.Now()
	say := func(f string, a ...any) { t.Logf("%5.1f sn "+f, append([]any{time.Since(began).Seconds()}, a...)...) }
	r := &Runner{Exe: exe, Start: WindowsStarter(nil), ProbeEvery: 3 * time.Second,
		OnEvent:    func(name string, data any) { say("%s %+v", name, data) },
		OnFallback: func() { say("yedeğe geçildi") }}
	ctx, cancel := context.WithTimeout(context.Background(), 40*time.Second)
	defer cancel()
	src := Source{Width: 1920, Height: 1080}
	fell := false
	for ctx.Err() == nil {
		n := counter{}
		rctx, stop := ctx, context.CancelFunc(func() {})
		if fell {
			rctx, stop = context.WithTimeout(ctx, 4*time.Second)
		}
		enc, err := r.RunNotify(rctx, src, Medium, "", &n, func(e string) { say("ilk görüntü: %s", e) })
		stop()
		say("bitti: %s, %d bayt, err=%v", enc, n.n, err)
		if fell && err == nil && n.n > 0 {
			return
		}
		if err == ErrRestored {
			fell = true
			continue
		}
		time.Sleep(time.Second)
	}
	t.Fatal("hızlı yakalamaya dönülmedi")
}

type counter struct{ n int }

func (c *counter) Write(p []byte) (int, error) { c.n += len(p); return len(p), nil }
