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
