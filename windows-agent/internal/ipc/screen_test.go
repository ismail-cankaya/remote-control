package ipc

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/protocol"
)

func TestNotifyReachesHandlerWithoutReply(t *testing.T) {
	var mu sync.Mutex
	var got []string
	conn, _, _ := pair(t, func(ctx context.Context, m string, p json.RawMessage) (any, *protocol.Error) {
		mu.Lock()
		got = append(got, m+" "+string(p))
		mu.Unlock()
		return nil, nil
	})
	for i, x := range []string{"0.1", "0.2", "0.3"} {
		if err := conn.Notify("screen.input", map[string]any{"t": "move", "x": json.RawMessage(x), "y": i}); err != nil {
			t.Fatal(err)
		}
	}
	// Ardından gelen çağrı yanıtlanır; bildirimler yanıt üretmediği için id karışmaz.
	if _, err := conn.Call(context.Background(), "echo", nil); err != nil {
		t.Fatal(err)
	}
	mu.Lock()
	defer mu.Unlock()
	want := []string{
		`screen.input {"t":"move","x":0.1,"y":0}`,
		`screen.input {"t":"move","x":0.2,"y":1}`,
		`screen.input {"t":"move","x":0.3,"y":2}`,
		`echo {}`,
	}
	if strings.Join(got, "|") != strings.Join(want, "|") {
		t.Fatalf("işlenen = %v", got)
	}
}

func TestCallUsesContextDeadline(t *testing.T) {
	conn, _, _ := pair(t, func(ctx context.Context, m string, p json.RawMessage) (any, *protocol.Error) {
		time.Sleep(300 * time.Millisecond)
		return map[string]bool{"approved": true}, nil
	})
	conn.Timeout = 100 * time.Millisecond
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	res, err := conn.Call(ctx, "screen.confirm", nil)
	if err != nil || string(res) != `{"approved":true}` {
		t.Fatalf("Call = %s, %v", res, err)
	}
	// Son tarihi olmayan bağlamda Timeout geçerli.
	if _, err := conn.Call(context.Background(), "screen.confirm", nil); !errors.Is(err, ErrTimeout) {
		t.Fatalf("err = %v, want ErrTimeout", err)
	}
}

// mediaPair: kullanıcıya da açık DACL ile medya borusu (test süreci SYSTEM değil).
func mediaPair(t *testing.T) (*MediaReader, *MediaWriter) {
	t.Helper()
	name := RandomMediaName()
	l, err := listenMedia(name, pipeSDDL(userSID(t)))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { l.Close() })
	type res struct {
		w   *MediaWriter
		err error
	}
	dialed := make(chan res, 1)
	go func() {
		w, err := DialMedia(name, selfCheck)
		dialed <- res{w, err}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	r, err := l.Accept(ctx, uint32(os.Getpid()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { r.Close() })
	d := <-dialed
	if d.err != nil {
		t.Fatal(d.err)
	}
	t.Cleanup(func() { d.w.Close() })
	return r, d.w
}

func TestMediaRoundTrip(t *testing.T) {
	r, w := mediaPair(t)
	video := bytes.Repeat([]byte{0, 0, 0, 1, 0x65, 0xAA}, 50_000) // 300 KB
	go func() {
		_ = w.WriteVideo(video[:10])
		_ = w.WriteEvent("desktopChanged", map[string]bool{"secure": true})
		_ = w.WriteVideo(video)
	}()
	kind, p, err := r.Next()
	if err != nil || kind != MediaVideo || !bytes.Equal(p, video[:10]) {
		t.Fatalf("1: %d %v %v", kind, len(p), err)
	}
	kind, p, err = r.Next()
	if err != nil || kind != MediaEvent || string(p) != `{"data":{"secure":true},"event":"desktopChanged"}` {
		t.Fatalf("2: %d %s %v", kind, p, err)
	}
	var all []byte
	for len(all) < len(video) {
		kind, p, err = r.Next()
		if err != nil || kind != MediaVideo {
			t.Fatalf("3: %d %v", kind, err)
		}
		all = append(all, p...)
	}
	if !bytes.Equal(all, video) {
		t.Fatal("video baytları farklı")
	}
	w.Close()
	if _, _, err := r.Next(); err == nil {
		t.Fatal("kapanınca hata bekleniyordu")
	}
}

func TestMediaWriterSplitsLargeVideo(t *testing.T) {
	var buf bytes.Buffer
	w := &MediaWriter{w: &buf}
	big := bytes.Repeat([]byte{7}, MaxMediaFrame+10)
	if err := w.WriteVideo(big); err != nil {
		t.Fatal(err)
	}
	r := NewMediaReader(&buf)
	_, p1, err := r.Next()
	if err != nil || len(p1) != MaxMediaFrame {
		t.Fatalf("1: %d %v", len(p1), err)
	}
	_, p2, err := r.Next()
	if err != nil || len(p2) != 10 {
		t.Fatalf("2: %d %v", len(p2), err)
	}
}

func TestMediaRejectsOversizedFrame(t *testing.T) {
	hdr := []byte{MediaVideo, 0x01, 0x00, 0x10, 0x00} // 1 MiB + 1
	r := NewMediaReader(bytes.NewReader(hdr))
	if _, _, err := r.Next(); !errors.Is(err, ErrFrameTooLarge) {
		t.Fatalf("err = %v, want ErrFrameTooLarge", err)
	}
}

func TestSystemOnlyDACL(t *testing.T) {
	if systemOnlySDDL != "D:P(A;;GA;;;SY)" {
		t.Fatalf("SDDL = %q", systemOnlySDDL)
	}
	l, err := ListenSystemOnly(RandomScreenName())
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	sd, err := windows.GetSecurityInfo(l.h, windows.SE_KERNEL_OBJECT, windows.DACL_SECURITY_INFORMATION)
	if err != nil {
		t.Fatal(err)
	}
	dacl, _, err := sd.DACL()
	if err != nil || dacl == nil || dacl.AceCount != 1 {
		t.Fatalf("DACL = %s (%v)", sd.String(), err)
	}
	// Test süreci SYSTEM değil: bağlanamamalı.
	if c, err := Dial(l.Name(), nil); err == nil {
		c.Close()
		t.Fatal("SYSTEM olmayan süreç bağlandı")
	}
	ml, err := ListenMedia(RandomMediaName())
	if err != nil {
		t.Fatal(err)
	}
	defer ml.Close()
	if w, err := DialMedia(ml.Name(), nil); err == nil {
		w.Close()
		t.Fatal("SYSTEM olmayan süreç medya borusuna bağlandı")
	}
}

func TestScreenNamesDistinct(t *testing.T) {
	s, m := RandomScreenName(), RandomMediaName()
	if !strings.HasPrefix(s, ScreenPipePrefix) || !strings.HasPrefix(m, MediaPipePrefix) || strings.HasPrefix(s, MediaPipePrefix) {
		t.Fatalf("adlar: %s %s", s, m)
	}
	if len(s) != len(ScreenPipePrefix)+32 || len(m) != len(MediaPipePrefix)+32 {
		t.Fatalf("uzunluk: %s %s", s, m)
	}
}
