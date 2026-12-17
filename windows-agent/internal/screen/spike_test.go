//go:build spike

// Sivri uç (Faz 5 / Task 2): bu PC'de FFmpeg kodlayıcıları ve pion. Ekranı yalnız okur.
// Çalıştırma: go test -tags spike ./internal/screen -run TestSpike -v
package screen

import (
	"bytes"
	"context"
	"errors"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"
	"github.com/pion/webrtc/v4/pkg/media"
	"github.com/pion/webrtc/v4/pkg/media/h264reader"
)

func ffmpegExe(t *testing.T) string {
	p, err := filepath.Abs("../../bin/ffmpeg.exe")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(p); err != nil {
		t.Skipf("ffmpeg.exe yok (scripts/build.ps1 çalıştırın): %v", err)
	}
	return p
}

// spikeEncoders: kodlayıcı → filtre/kodlayıcı seçenekleri.
var spikeEncoders = []struct {
	name string
	opts []string
}{
	{"h264_nvenc", []string{"-vf", "hwdownload,format=bgra", "-c:v", "h264_nvenc", "-preset", "p1", "-tune", "ull", "-zerolatency", "1", "-rc", "cbr"}},
	{"h264_qsv", []string{"-vf", "hwmap=derive_device=qsv,format=qsv", "-c:v", "h264_qsv", "-preset", "veryfast", "-low_power", "1"}},
	{"h264_amf", []string{"-c:v", "h264_amf", "-usage", "ultralowlatency", "-rc", "cbr"}},
	{"h264_mf", []string{"-vf", "hwdownload,format=bgra,format=nv12", "-c:v", "h264_mf", "-hw_encoding", "0", "-scenario", "display_remoting", "-rate_control", "cbr"}},
}

func spikeArgs(opts []string) []string {
	a := []string{"-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "ddagrab=output_idx=0:framerate=30:draw_mouse=1"}
	a = append(a, opts...)
	return append(a, "-bf", "0", "-g", "30", "-b:v", "4000000", "-maxrate", "4000000", "-bufsize", "2000000", "-f", "h264", "-")
}

// captureFor çalıştırır, ilk start code'a kadar geçen süreyi ve d süredeki baytları döner.
func captureFor(t *testing.T, exe string, args []string, d time.Duration) (first time.Duration, out []byte, stderr string) {
	ctx, cancel := context.WithTimeout(context.Background(), d)
	defer cancel()
	cmd := exec.CommandContext(ctx, exe, args...)
	var eb bytes.Buffer
	cmd.Stderr = &eb
	r, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatal(err)
	}
	start := time.Now()
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	buf := make([]byte, 64*1024)
	for {
		n, err := r.Read(buf)
		if n > 0 {
			if first == 0 && bytes.Contains(append(out, buf[:n]...), []byte{0, 0, 0, 1}) {
				first = time.Since(start)
			}
			out = append(out, buf[:n]...)
		}
		if err != nil {
			break
		}
	}
	_ = cmd.Wait()
	return first, out, eb.String()
}

func nalCount(b []byte) int {
	r, err := h264reader.NewReader(bytes.NewReader(b))
	if err != nil {
		return 0
	}
	n := 0
	for {
		if _, err := r.NextNAL(); err != nil {
			return n
		}
		n++
	}
}

func TestSpikeFFmpeg(t *testing.T) {
	exe := ffmpegExe(t)
	for _, e := range spikeEncoders {
		args := spikeArgs(e.opts)
		first, out, stderr := captureFor(t, exe, args, 3*time.Second)
		if len(out) == 0 {
			t.Logf("%s: yok — %s", e.name, strings.TrimSpace(firstLine(stderr)))
			continue
		}
		t.Logf("%s: ilk NAL %d ms, 3 sn'de %d NAL, %d bayt\n  komut: ffmpeg %s",
			e.name, first.Milliseconds(), nalCount(out), len(out), strings.Join(args, " "))
	}
}

func firstLine(s string) string {
	if i := strings.IndexByte(s, '\n'); i >= 0 {
		return s[:i]
	}
	return s
}

// TestSpikePion: aynı süreçte iki uç; H.264 izi ve input DataChannel'ı.
func TestSpikePion(t *testing.T) {
	sample := spikeSample(t)

	se := webrtc.SettingEngine{}
	se.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	se.SetICEMulticastDNSMode(0) // ice.MulticastDNSModeDisabled — sivri uçta yerel
	api := webrtc.NewAPI(webrtc.WithSettingEngine(se))

	agent, err := api.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	defer agent.Close()
	client, err := api.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	defer client.Close()

	track, err := webrtc.NewTrackLocalStaticSample(webrtc.RTPCodecCapability{
		MimeType: webrtc.MimeTypeH264, ClockRate: 90000,
		SDPFmtpLine: "level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f",
	}, "video", "screen")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := agent.AddTrack(track); err != nil {
		t.Fatal(err)
	}
	gotMsg := make(chan string, 1)
	dc, err := agent.CreateDataChannel("input", nil)
	if err != nil {
		t.Fatal(err)
	}
	dc.OnMessage(func(m webrtc.DataChannelMessage) { gotMsg <- string(m.Data) })

	gotRTP := make(chan int, 1)
	client.OnTrack(func(tr *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		n := 0
		for {
			if _, _, err := tr.ReadRTP(); err != nil {
				return
			}
			n++
			if n == 10 {
				gotRTP <- n
			}
		}
	})
	client.OnDataChannel(func(d *webrtc.DataChannel) {
		d.OnOpen(func() { _ = d.SendText(`{"t":"move","x":0.5,"y":0.5}`) })
	})

	offer, err := agent.CreateOffer(nil)
	if err != nil {
		t.Fatal(err)
	}
	done := webrtc.GatheringCompletePromise(agent)
	if err := agent.SetLocalDescription(offer); err != nil {
		t.Fatal(err)
	}
	<-done
	if err := client.SetRemoteDescription(*agent.LocalDescription()); err != nil {
		t.Fatal(err)
	}
	ans, err := client.CreateAnswer(nil)
	if err != nil {
		t.Fatal(err)
	}
	cdone := webrtc.GatheringCompletePromise(client)
	if err := client.SetLocalDescription(ans); err != nil {
		t.Fatal(err)
	}
	<-cdone
	if err := agent.SetRemoteDescription(*client.LocalDescription()); err != nil {
		t.Fatal(err)
	}

	stop := make(chan struct{})
	defer close(stop)
	go func() {
		r, _ := h264reader.NewReader(bytes.NewReader(sample))
		tick := time.NewTicker(33 * time.Millisecond)
		defer tick.Stop()
		for {
			select {
			case <-stop:
				return
			case <-tick.C:
			}
			nal, err := r.NextNAL()
			if errors.Is(err, io.EOF) {
				r, _ = h264reader.NewReader(bytes.NewReader(sample))
				continue
			}
			if err != nil {
				return
			}
			_ = track.WriteSample(media.Sample{Data: nal.Data, Duration: 33 * time.Millisecond})
		}
	}()

	select {
	case n := <-gotRTP:
		t.Logf("pion: %d RTP paketi alındı", n)
	case <-time.After(10 * time.Second):
		t.Fatal("RTP gelmedi")
	}
	select {
	case m := <-gotMsg:
		t.Logf("pion: DataChannel mesajı %s", m)
	case <-time.After(5 * time.Second):
		t.Fatal("DataChannel mesajı gelmedi")
	}
}

// spikeSample: varsa ekrandan, yoksa sentetik görüntüden 1 sn H.264.
func spikeSample(t *testing.T) []byte {
	exe := ffmpegExe(t)
	_, out, _ := captureFor(t, exe, spikeArgs(spikeEncoders[3].opts), 2*time.Second)
	if len(out) > 0 {
		return out
	}
	_, out, stderr := captureFor(t, exe, []string{"-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=30", "-t", "1", "-pix_fmt", "yuv420p", "-c:v", "h264_mf", "-hw_encoding", "0", "-bf", "0", "-g", "30", "-f", "h264", "-"}, 10*time.Second)
	if len(out) == 0 {
		t.Fatalf("örnek H.264 üretilemedi: %s", stderr)
	}
	t.Log("ekran yakalanamadı; sentetik örnek kullanıldı")
	return out
}
