package capture

import (
	"bytes"
	"context"
	"errors"
	"io"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"
)

// fakeProc: stdout'a verilen baytları yazar, sonra exit kapanana ya da Kill'e kadar bekler.
type fakeProc struct {
	r      *io.PipeReader
	w      *io.PipeWriter
	stderr string
	exited chan struct{}
	once   sync.Once
	killed bool
	waited bool
	mu     sync.Mutex
}

func newFakeProc(stdout []byte, exitAfter bool, stderr string) *fakeProc {
	r, w := io.Pipe()
	p := &fakeProc{r: r, w: w, stderr: stderr, exited: make(chan struct{})}
	go func() {
		if len(stdout) > 0 {
			_, _ = w.Write(stdout)
		}
		if exitAfter {
			p.exit()
		}
	}()
	return p
}

func (p *fakeProc) exit() {
	p.once.Do(func() {
		_ = p.w.Close()
		close(p.exited)
	})
}

func (p *fakeProc) Stdout() io.Reader { return p.r }
func (p *fakeProc) Stderr() string    { return p.stderr }
func (p *fakeProc) Wait() error {
	<-p.exited
	p.mu.Lock()
	p.waited = true
	p.mu.Unlock()
	return nil
}
func (p *fakeProc) Kill() error {
	p.mu.Lock()
	p.killed = true
	p.mu.Unlock()
	p.exit()
	return nil
}

type fakeStarter struct {
	mu    sync.Mutex
	procs map[string]func() *fakeProc // kodlayıcı → süreç
	calls []string
	descs []string
	last  *fakeProc
}

func (f *fakeStarter) start(_ context.Context, exe string, args []string, desktop string) (Proc, error) {
	enc := ""
	for i, a := range args {
		if a == "-c:v" && i+1 < len(args) {
			enc = args[i+1]
		}
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, enc)
	f.descs = append(f.descs, desktop)
	mk, ok := f.procs[enc]
	if !ok {
		return nil, errors.New("başlatılamadı")
	}
	p := mk()
	f.last = p
	return p, nil
}

type events struct {
	mu    sync.Mutex
	names []string
	data  []any
}

func (e *events) add(name string, data any) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.names = append(e.names, name)
	e.data = append(e.data, data)
}

// syncBuf: Run'ın yazdığı baytlar (eşzamanlı okunur).
type syncBuf struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (s *syncBuf) Write(p []byte) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.Write(p)
}

func (s *syncBuf) Len() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.Len()
}

var nal = []byte{0, 0, 0, 1, 0x67, 0x42}

func silent() *fakeProc    { return newFakeProc(nil, true, "Cannot load nvcuda.dll") }
func streaming() *fakeProc { return newFakeProc(nal, false, "") }

func TestFallsBackWhenEncoderExitsSilently(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{
		"h264_nvenc": silent,
		"h264_qsv":   streaming,
	}}
	ev := &events{}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start, OnEvent: ev.add}
	ctx, cancel := context.WithCancel(context.Background())
	var out syncBuf
	done := make(chan struct{})
	var enc string
	var err error
	go func() {
		enc, err = r.Run(ctx, 0, Medium, "", &out)
		close(done)
	}()
	waitFor(t, func() bool { return out.Len() > 0 })
	cancel()
	<-done
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	if enc != "h264_qsv" {
		t.Fatalf("encoder = %q, want h264_qsv", enc)
	}
	if !slices.Equal(ev.names, []string{"encoderFailed"}) {
		t.Fatalf("olaylar = %v", ev.names)
	}
	d := ev.data[0].(EncoderFailed)
	if d.Encoder != "h264_nvenc" || !strings.Contains(d.Message, "nvcuda") {
		t.Fatalf("olay verisi = %+v", d)
	}
	if fs.descs[0] != "" {
		t.Fatalf("desktop = %q", fs.descs[0])
	}
}

func TestAllEncodersFail(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{
		"h264_nvenc": silent, "h264_qsv": silent, "h264_amf": silent, "h264_mf": silent,
	}}
	ev := &events{}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start, OnEvent: ev.add}
	_, err := r.Run(context.Background(), 0, Low, "", io.Discard)
	if !errors.Is(err, ErrNoEncoder) {
		t.Fatalf("err = %v, want ErrNoEncoder", err)
	}
	if len(ev.names) != 4 {
		t.Fatalf("olay sayısı = %d, want 4", len(ev.names))
	}
}

func TestStartErrorCountsAsEncoderFailure(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{"h264_mf": streaming}}
	ev := &events{}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start, OnEvent: ev.add}
	ctx, cancel := context.WithCancel(context.Background())
	var out syncBuf
	go func() { waitFor(t, func() bool { return out.Len() > 0 }); cancel() }()
	enc, err := r.Run(ctx, 0, Low, "", &out)
	if err != nil || enc != "h264_mf" {
		t.Fatalf("Run = %q, %v", enc, err)
	}
	if len(ev.names) != 3 {
		t.Fatalf("olay sayısı = %d, want 3", len(ev.names))
	}
}

func TestCaptureErrorDoesNotFallBack(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{
		"h264_nvenc": func() *fakeProc {
			return newFakeProc(nil, true, "[Parsed_ddagrab_0 @ 0001] Desktop duplication access denied\nError opening input")
		},
		"h264_qsv": streaming,
	}}
	ev := &events{}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start, OnEvent: ev.add}
	_, err := r.Run(context.Background(), 0, Medium, "", io.Discard)
	if !errors.Is(err, ErrCapture) {
		t.Fatalf("err = %v, want ErrCapture", err)
	}
	if len(fs.calls) != 1 || len(ev.names) != 0 {
		t.Fatalf("çağrılar = %v, olaylar = %v", fs.calls, ev.names)
	}
}

func TestStopKillsProcess(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{"h264_nvenc": streaming}}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start}
	ctx, cancel := context.WithCancel(context.Background())
	var out syncBuf
	done := make(chan error, 1)
	go func() {
		_, err := r.Run(ctx, 1, High, `winsta0\Winlogon`, &out)
		done <- err
	}()
	waitFor(t, func() bool { return out.Len() > 0 })
	cancel()
	select {
	case err := <-done:
		if err != nil {
			t.Fatalf("Run: %v", err)
		}
	case <-time.After(time.Second):
		t.Fatal("Run 1 sn içinde dönmedi")
	}
	p := fs.last
	p.mu.Lock()
	defer p.mu.Unlock()
	if !p.killed || !p.waited {
		t.Fatalf("killed=%v waited=%v", p.killed, p.waited)
	}
	if fs.descs[0] != `winsta0\Winlogon` {
		t.Fatalf("desktop = %q", fs.descs[0])
	}
}

func TestProcessExitAfterStreamingReturnsError(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{
		"h264_nvenc": func() *fakeProc { return newFakeProc(nal, true, "") },
	}}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start}
	enc, err := r.Run(context.Background(), 0, Medium, "", io.Discard)
	if enc != "h264_nvenc" || !errors.Is(err, ErrExited) {
		t.Fatalf("Run = %q, %v; want h264_nvenc, ErrExited", enc, err)
	}
}

func TestRemembersLastGoodEncoder(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{
		"h264_nvenc": silent,
		"h264_amf":   streaming,
	}}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start}
	for i := 0; i < 2; i++ {
		ctx, cancel := context.WithCancel(context.Background())
		var out syncBuf
		go func() { waitFor(t, func() bool { return out.Len() > 0 }); cancel() }()
		if enc, err := r.Run(ctx, 0, Medium, "", &out); err != nil || enc != "h264_amf" {
			t.Fatalf("Run %d = %q, %v", i, enc, err)
		}
	}
	want := []string{"h264_nvenc", "h264_qsv", "h264_amf", "h264_amf"}
	if !slices.Equal(fs.calls, want) {
		t.Fatalf("çağrılar = %v, want %v", fs.calls, want)
	}
}

func waitFor(t *testing.T, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatal("koşul gerçekleşmedi")
		}
		time.Sleep(5 * time.Millisecond)
	}
}

func TestRunNotifyReportsEncoderOnFirstBytes(t *testing.T) {
	fs := &fakeStarter{procs: map[string]func() *fakeProc{"h264_nvenc": silent, "h264_qsv": streaming}}
	r := &Runner{Exe: "ffmpeg.exe", Start: fs.start}
	ctx, cancel := context.WithCancel(context.Background())
	got := make(chan string, 2)
	done := make(chan struct{})
	go func() {
		_, _ = r.RunNotify(ctx, 0, Medium, "", io.Discard, func(enc string) { got <- enc })
		close(done)
	}()
	select {
	case enc := <-got:
		if enc != "h264_qsv" {
			t.Fatalf("başlayan = %q", enc)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("started çağrılmadı")
	}
	cancel()
	<-done
	if len(got) != 0 {
		t.Fatal("started birden çok çağrıldı")
	}
}
