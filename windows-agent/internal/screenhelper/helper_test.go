package screenhelper

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/screen/capture"
	"remotecontrol/windows-agent/internal/screen/input"
)

// fakeCapturer: her Run çağrısını kaydeder, bir bayt yazar ve ctx bitene kadar bekler.
type fakeCapturer struct {
	mu    sync.Mutex
	calls []runCall
	ctxs  []context.Context
}

type runCall struct {
	monitor int
	quality capture.Quality
	desktop string
}

func (f *fakeCapturer) Run(ctx context.Context, src capture.Source, q capture.Quality, desktop string, out io.Writer, started func(string)) (string, error) {
	f.mu.Lock()
	f.calls = append(f.calls, runCall{src.Index, q, desktop})
	f.ctxs = append(f.ctxs, ctx)
	f.mu.Unlock()
	_, _ = out.Write([]byte{0, 0, 0, 1})
	if started != nil {
		started("h264_nvenc")
	}
	<-ctx.Done()
	return "h264_nvenc", nil
}

func (f *fakeCapturer) snapshot() ([]runCall, []context.Context) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.calls), slices.Clone(f.ctxs)
}

type fakeDesktops struct {
	mu     sync.Mutex
	name   string
	secure bool
}

func (d *fakeDesktops) Current() (string, bool) {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.name, d.secure
}

func (d *fakeDesktops) set(name string, secure bool) {
	d.mu.Lock()
	d.name, d.secure = name, secure
	d.mu.Unlock()
}

type fakeGate struct {
	mu       sync.Mutex
	elevated bool
	atCursor bool // imlecin altındaki (arka plandaki) pencere yükseltilmiş
}

func (g *fakeGate) CursorElevated() bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	return g.atCursor
}

func (g *fakeGate) ForegroundElevated() bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	return g.elevated
}

type fakeMedia struct {
	mu     sync.Mutex
	events []string
	bytes  int
}

func (m *fakeMedia) Write(p []byte) (int, error) {
	m.mu.Lock()
	m.bytes += len(p)
	m.mu.Unlock()
	return len(p), nil
}

func (m *fakeMedia) WriteEvent(name string, data any) error {
	b, _ := json.Marshal(data)
	m.mu.Lock()
	m.events = append(m.events, name+" "+string(b))
	m.mu.Unlock()
	return nil
}

func (m *fakeMedia) snapshot() []string {
	m.mu.Lock()
	defer m.mu.Unlock()
	return slices.Clone(m.events)
}

type fakeInj struct {
	mu  sync.Mutex
	log []string
}

func (f *fakeInj) add(s string) { f.mu.Lock(); f.log = append(f.log, s); f.mu.Unlock() }
func (f *fakeInj) Move(x, y int) error {
	f.add(fmt.Sprintf("move %d,%d", x, y))
	return nil
}
func (f *fakeInj) Button(b string, down bool) error {
	f.add(fmt.Sprintf("button %s %v", b, down))
	return nil
}
func (f *fakeInj) MoveBy(dx, dy int) error {
	f.add(fmt.Sprintf("moveBy %d,%d", dx, dy))
	return nil
}
func (f *fakeInj) Wheel(dx, dy int) error { f.add(fmt.Sprintf("wheel %d,%d", dx, dy)); return nil }
func (f *fakeInj) Key(vk, scan uint16, ext, down bool) error {
	f.add(fmt.Sprintf("key %#x %v", vk, down))
	return nil
}
func (f *fakeInj) Text(s string) error { f.add("text " + s); return nil }
func (f *fakeInj) snapshot() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.log)
}

type fakeClock struct {
	mu sync.Mutex
	t  time.Time
}

func (c *fakeClock) Now() time.Time { c.mu.Lock(); defer c.mu.Unlock(); return c.t }
func (c *fakeClock) add(d time.Duration) {
	c.mu.Lock()
	c.t = c.t.Add(d)
	c.mu.Unlock()
}

type rig struct {
	h        *Helper
	cap      *fakeCapturer
	desk     *fakeDesktops
	gate     *fakeGate
	media    *fakeMedia
	inj      *fakeInj
	clock    *fakeClock
	switched *[]string
	cancel   context.CancelFunc
	done     chan error
}

var testMonitors = []Monitor{
	{Index: 0, Name: `\\.\DISPLAY1`, X: 0, Y: 0, Width: 1920, Height: 1080, Primary: true},
	{Index: 1, Name: `\\.\DISPLAY2`, X: -1280, Y: 0, Width: 1280, Height: 1024},
}

func newRig(t *testing.T, desktop string, secure bool) *rig {
	t.Helper()
	r := &rig{
		cap:   &fakeCapturer{},
		desk:  &fakeDesktops{name: desktop, secure: secure},
		gate:  &fakeGate{},
		media: &fakeMedia{},
		inj:   &fakeInj{},
		clock: &fakeClock{t: time.Date(2026, 12, 17, 12, 0, 0, 0, time.UTC)},
	}
	var mu sync.Mutex
	switched := []string{}
	r.switched = &switched
	r.h = New(Deps{
		Capture:  r.cap,
		Desktops: r.desk,
		Gate:     r.gate,
		Injector: r.inj,
		Media:    r.media,
		Monitors: func() ([]Monitor, error) { return testMonitors, nil },
		SwitchDesktop: func(name string) error {
			mu.Lock()
			switched = append(switched, name)
			mu.Unlock()
			return nil
		},
		Poll:  5 * time.Millisecond,
		Retry: 10 * time.Millisecond,
		Now:   r.clock.Now,
	})
	ctx, cancel := context.WithCancel(context.Background())
	r.cancel = cancel
	r.done = make(chan error, 1)
	go func() { r.done <- r.h.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		select {
		case <-r.done:
		case <-time.After(3 * time.Second):
			t.Error("Run dönmedi")
		}
	})
	return r
}

func (r *rig) call(t *testing.T, method string, params any) json.RawMessage {
	t.Helper()
	b, _ := json.Marshal(params)
	res, perr := r.h.Handle(context.Background(), method, b)
	if perr != nil {
		t.Fatalf("%s: %v", method, perr)
	}
	out, _ := json.Marshal(res)
	return out
}

func (r *rig) input(t *testing.T, ev string) {
	t.Helper()
	if _, perr := r.h.Handle(context.Background(), "screen.input", json.RawMessage(ev)); perr != nil {
		t.Fatalf("screen.input: %v", perr)
	}
}

func eventually(t *testing.T, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatalf("gerçekleşmedi: %s", what)
		}
		time.Sleep(2 * time.Millisecond)
	}
}

func count(events []string, prefix string) int {
	n := 0
	for _, e := range events {
		if len(e) >= len(prefix) && e[:len(prefix)] == prefix {
			n++
		}
	}
	return n
}

func TestMonitorsAndConfigureResult(t *testing.T) {
	r := newRig(t, "Default", false)
	got := r.call(t, "screen.monitors", map[string]any{})
	var m struct {
		Monitors []Monitor `json:"monitors"`
	}
	if err := json.Unmarshal(got, &m); err != nil || len(m.Monitors) != 2 || m.Monitors[1].X != -1280 {
		t.Fatalf("monitors = %s", got)
	}
	res := r.call(t, "screen.configure", map[string]any{"monitor": 1, "quality": "high"})
	if string(res) != `{"encoder":"h264_nvenc","width":1280,"height":1024}` {
		t.Fatalf("configure = %s", res)
	}
	calls, _ := r.cap.snapshot()
	if len(calls) != 1 || calls[0] != (runCall{1, capture.High, `winsta0\Default`}) {
		t.Fatalf("Run çağrıları = %+v", calls)
	}
}

func TestConfigureInvalidParams(t *testing.T) {
	r := newRig(t, "Default", false)
	for _, p := range []string{`{"monitor":5,"quality":"low"}`, `{"monitor":0,"quality":"ultra"}`, `{"monitor":-1,"quality":"low"}`} {
		if _, perr := r.h.Handle(context.Background(), "screen.configure", json.RawMessage(p)); perr == nil || perr.Code != "invalid_params" {
			t.Errorf("%s: %v", p, perr)
		}
	}
	if _, perr := r.h.Handle(context.Background(), "screen.nope", nil); perr == nil || perr.Code != "unknown_method" {
		t.Errorf("bilinmeyen metot: %v", perr)
	}
}

func TestDesktopSwitchRestartsCapture(t *testing.T) {
	r := newRig(t, "Default", false)
	r.call(t, "screen.setApproved", map[string]any{"approved": true})
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "medium"})
	r.desk.set("Winlogon", true)
	eventually(t, "Winlogon yakalaması", func() bool { c, _ := r.cap.snapshot(); return len(c) == 2 })
	r.desk.set("Default", false)
	eventually(t, "Default yakalaması", func() bool { c, _ := r.cap.snapshot(); return len(c) == 3 })
	calls, ctxs := r.cap.snapshot()
	want := []string{`winsta0\Default`, `winsta0\Winlogon`, `winsta0\Default`}
	for i, c := range calls {
		if c.desktop != want[i] {
			t.Fatalf("Run %d desktop = %q", i, c.desktop)
		}
	}
	for _, c := range ctxs[:2] {
		if c.Err() == nil {
			t.Fatal("eski yakalama durdurulmadı")
		}
	}
	ev := r.media.snapshot()
	if !slices.Equal(ev, []string{`desktopChanged {"secure":true}`, `desktopChanged {"secure":false}`}) {
		t.Fatalf("olaylar = %v", ev)
	}
	eventually(t, "giriş iş parçacığı masaüstü değiştirdi", func() bool {
		return slices.Equal(*r.switched, []string{"Default", "Winlogon", "Default"})
	})
}

func TestSecureDesktopWithoutApprovalWithholdsVideo(t *testing.T) {
	r := newRig(t, "Winlogon", true)
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "low"})
	time.Sleep(50 * time.Millisecond) // birkaç yoklama
	if c, _ := r.cap.snapshot(); len(c) != 0 {
		t.Fatalf("onaysız güvenli masaüstü yakalandı: %+v", c)
	}
	if ev := r.media.snapshot(); !slices.Equal(ev, []string{`elevationRequired {"reason":"secure_desktop"}`}) {
		t.Fatalf("olaylar = %v", ev)
	}
	r.input(t, `{"t":"key","code":"KeyA","down":true}`)
	eventually(t, "giriş engellendi", r.h.mapper.Blocked)
	r.call(t, "screen.setApproved", map[string]any{"approved": true})
	eventually(t, "onay sonrası yakalama", func() bool { c, _ := r.cap.snapshot(); return len(c) == 1 })
	if c, _ := r.cap.snapshot(); c[0].desktop != `winsta0\Winlogon` {
		t.Fatalf("desktop = %q", c[0].desktop)
	}
	if log := r.inj.snapshot(); len(log) != 0 {
		t.Fatalf("onaysız giriş uygulandı: %v", log)
	}
	r.input(t, `{"t":"key","code":"KeyA","down":true}`)
	eventually(t, "onaylı giriş", func() bool { return len(r.inj.snapshot()) == 1 })
	// Yetki yayın sürerken bitti: görüntü kesilir ve kumandaya yeniden haber verilir.
	r.call(t, "screen.setApproved", map[string]any{"approved": false})
	eventually(t, "yeniden onay isteği", func() bool {
		n := 0
		for _, e := range r.media.snapshot() {
			if e == `elevationRequired {"reason":"secure_desktop"}` {
				n++
			}
		}
		return n == 2
	})
	time.Sleep(50 * time.Millisecond)
	if c, _ := r.cap.snapshot(); len(c) != 1 {
		t.Fatalf("yetkisiz yakalama sürdü: %+v", c)
	}
}

func TestElevatedForegroundBlocksInputUntilApproved(t *testing.T) {
	r := newRig(t, "Default", false)
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "medium"})
	r.gate.mu.Lock()
	r.gate.elevated = true
	r.gate.mu.Unlock()
	r.input(t, `{"t":"move","x":0.5,"y":0.5}`)
	r.input(t, `{"t":"move","x":0.6,"y":0.5}`)
	eventually(t, "elevated_window olayı", func() bool { return count(r.media.snapshot(), "elevationRequired") == 1 })
	r.clock.add(4 * time.Second)
	r.input(t, `{"t":"move","x":0.7,"y":0.5}`)
	time.Sleep(20 * time.Millisecond)
	if n := count(r.media.snapshot(), "elevationRequired"); n != 1 {
		t.Fatalf("5 sn dolmadan %d olay", n)
	}
	r.clock.add(2 * time.Second)
	r.input(t, `{"t":"move","x":0.8,"y":0.5}`)
	eventually(t, "ikinci olay", func() bool { return count(r.media.snapshot(), "elevationRequired") == 2 })
	if ev := r.media.snapshot(); ev[0] != `elevationRequired {"reason":"elevated_window"}` {
		t.Fatalf("olay = %v", ev)
	}
	if log := r.inj.snapshot(); len(log) != 0 {
		t.Fatalf("engellenmeliydi: %v", log)
	}
	r.call(t, "screen.setApproved", map[string]any{"approved": true})
	r.input(t, `{"t":"move","x":0,"y":0}`)
	eventually(t, "onay sonrası giriş", func() bool {
		return slices.Equal(r.inj.snapshot(), []string{"move 0,0"})
	})
}

func TestPipeCloseReleasesKeys(t *testing.T) {
	r := newRig(t, "Default", false)
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "medium"})
	r.input(t, `{"t":"key","code":"ControlLeft","down":true}`)
	eventually(t, "Ctrl basıldı", func() bool { return len(r.inj.snapshot()) == 1 })
	r.cancel()
	select {
	case <-r.done:
	case <-time.After(2 * time.Second):
		t.Fatal("Run dönmedi")
	}
	r.done <- nil // Cleanup için
	if log := r.inj.snapshot(); !slices.Equal(log, []string{"key 0xa2 true", "key 0xa2 false"}) {
		t.Fatalf("giriş = %v", log)
	}
	_, ctxs := r.cap.snapshot()
	if ctxs[0].Err() == nil {
		t.Fatal("yakalama durmadı")
	}
}

func TestConfigureRestartsWithNewMonitor(t *testing.T) {
	r := newRig(t, "Default", false)
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "medium"})
	r.call(t, "screen.configure", map[string]any{"monitor": 1, "quality": "low"})
	calls, ctxs := r.cap.snapshot()
	if len(calls) != 2 || calls[1] != (runCall{1, capture.Low, `winsta0\Default`}) {
		t.Fatalf("çağrılar = %+v", calls)
	}
	if ctxs[0].Err() == nil {
		t.Fatal("ilk yakalama durmadı")
	}
	// Konum yeni monitöre göre: x=0 → -1280.
	r.input(t, `{"t":"move","x":0,"y":0}`)
	eventually(t, "move", func() bool { return slices.Equal(r.inj.snapshot(), []string{"move -1280,0"}) })
}

func TestCaptureErrorRetries(t *testing.T) {
	failing := &flakyCapturer{fails: 2}
	h := New(Deps{
		Capture:       failing,
		Desktops:      &fakeDesktops{name: "Default"},
		Gate:          &fakeGate{},
		Injector:      &fakeInj{},
		Media:         &fakeMedia{},
		Monitors:      func() ([]Monitor, error) { return testMonitors, nil },
		SwitchDesktop: func(string) error { return nil },
		Poll:          5 * time.Millisecond,
		Retry:         5 * time.Millisecond,
	})
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = h.Run(ctx) }()
	b, _ := json.Marshal(map[string]any{"monitor": 0, "quality": "low"})
	if _, perr := h.Handle(ctx, "screen.configure", b); perr != nil {
		t.Fatal(perr)
	}
	eventually(t, "üçüncü deneme", func() bool { return failing.n() >= 3 })
}

type flakyCapturer struct {
	mu    sync.Mutex
	calls int
	fails int
	err   error // nil: capture.ErrCapture
}

func (f *flakyCapturer) failErr() error {
	if f.err != nil {
		return f.err
	}
	return capture.ErrCapture
}

func (f *flakyCapturer) n() int { f.mu.Lock(); defer f.mu.Unlock(); return f.calls }

func (f *flakyCapturer) Run(ctx context.Context, src capture.Source, q capture.Quality, desktop string, out io.Writer, started func(string)) (string, error) {
	f.mu.Lock()
	f.calls++
	n := f.calls
	f.mu.Unlock()
	if n <= f.fails {
		return "", f.failErr()
	}
	if started != nil {
		started("h264_mf")
	}
	<-ctx.Done()
	return "h264_mf", nil
}

var _ input.Injector = (*fakeInj)(nil)

func flakyHelper(t *testing.T, c Capturer) *Helper {
	t.Helper()
	h := New(Deps{
		Capture:       c,
		Desktops:      &fakeDesktops{name: "Default"},
		Gate:          &fakeGate{},
		Injector:      &fakeInj{},
		Media:         &fakeMedia{},
		Monitors:      func() ([]Monitor, error) { return testMonitors, nil },
		SwitchDesktop: func(string) error { return nil },
		Poll:          5 * time.Millisecond,
		Retry:         5 * time.Millisecond,
	})
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	go func() { _ = h.Run(ctx) }()
	return h
}

// Ekran kapalıyken ilk yakalama denemeleri düşer; configure yeniden denemeleri bekler.
func TestConfigureWaitsThroughCaptureRetries(t *testing.T) {
	h := flakyHelper(t, &flakyCapturer{fails: 2})
	b, _ := json.Marshal(map[string]any{"monitor": 0, "quality": "low"})
	res, perr := h.Handle(context.Background(), "screen.configure", b)
	if perr != nil {
		t.Fatal(perr)
	}
	if r := res.(ConfigureResult); r.Encoder != "h264_mf" || r.NoEncoder {
		t.Fatalf("configure = %+v", r)
	}
}

func TestConfigureReportsNoEncoder(t *testing.T) {
	h := flakyHelper(t, &flakyCapturer{fails: 1000, err: capture.ErrNoEncoder})
	b, _ := json.Marshal(map[string]any{"monitor": 0, "quality": "low"})
	res, perr := h.Handle(context.Background(), "screen.configure", b)
	if perr != nil {
		t.Fatal(perr)
	}
	if r := res.(ConfigureResult); r.Encoder != "" || !r.NoEncoder {
		t.Fatalf("configure = %+v", r)
	}
}

// Ön plan normal, imlecin altındaki arka plan penceresi yönetici: tıklama ve tekerlek engellenir,
// hareket ve klavye geçer.
func TestElevatedWindowUnderCursorBlocksClickAndWheel(t *testing.T) {
	r := newRig(t, "Default", false)
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "medium"})
	r.gate.mu.Lock()
	r.gate.atCursor = true
	r.gate.mu.Unlock()
	r.input(t, `{"t":"move","x":0,"y":0}`)
	r.input(t, `{"t":"button","b":"left","down":true}`)
	r.input(t, `{"t":"button","b":"left","down":false}`)
	r.input(t, `{"t":"wheel","dx":0,"dy":120}`)
	r.input(t, `{"t":"key","code":"KeyA","down":true}`)
	r.input(t, `{"t":"key","code":"KeyA","down":false}`)
	eventually(t, "klavye geçti", func() bool { return len(r.inj.snapshot()) == 3 })
	if log := r.inj.snapshot(); log[0] != "move 0,0" || strings.Contains(strings.Join(log, ";"), "button") || strings.Contains(strings.Join(log, ";"), "wheel") {
		t.Fatalf("uygulanan = %v", log)
	}
	eventually(t, "elevated_window olayı", func() bool { return count(r.media.snapshot(), "elevationRequired") == 1 })
}

// Kapalı ekran yakalanamaz: her redde ekran uyandırılır, kodlayıcı hatasında uyandırılmaz.
func TestRefusedCaptureWakesDisplay(t *testing.T) {
	for _, c := range []struct {
		err  error
		want int32
	}{{capture.ErrCapture, 2}, {capture.ErrExited, 0}} {
		var woke atomic.Int32
		h := flakyHelper(t, &flakyCapturer{fails: 2, err: c.err})
		h.d.Wake = func() { woke.Add(1) }
		b, _ := json.Marshal(map[string]any{"monitor": 0, "quality": "low"})
		if _, perr := h.Handle(context.Background(), "screen.configure", b); perr != nil {
			t.Fatal(perr)
		}
		eventually(t, "uyandırma", func() bool { return woke.Load() == c.want })
	}
}
