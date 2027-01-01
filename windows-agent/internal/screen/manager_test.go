package screen

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/screen/capture"
)

// fakeHelperProc: sahte ekran yardımcısı — kontrol çağrılarını yanıtlar, medya borusuna kare
// yazar; kontrol kapanınca çıkar.
type fakeHelperProc struct {
	mu       sync.Mutex
	calls    []string
	notifies []string
	exit     chan struct{}
	exitOnce sync.Once
	killed   bool
	media    *ipc.MediaWriter
	pw       *io.PipeWriter
	failCfg  bool
	cfgResp  string // boş değilse screen.configure yanıtı
}

func (f *fakeHelperProc) PID() uint32 { return 4242 }
func (f *fakeHelperProc) Wait() error { <-f.exit; return nil }
func (f *fakeHelperProc) Kill() error {
	f.mu.Lock()
	f.killed = true
	f.mu.Unlock()
	f.quit()
	return nil
}
func (f *fakeHelperProc) quit() {
	f.exitOnce.Do(func() {
		close(f.exit)
		_ = f.pw.Close()
	})
}

func (f *fakeHelperProc) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	b, _ := json.Marshal(params)
	f.mu.Lock()
	f.calls = append(f.calls, method+" "+string(b))
	fail, resp := f.failCfg, f.cfgResp
	f.mu.Unlock()
	switch method {
	case "screen.configure":
		if fail {
			return nil, errors.New("yardımcı yanıt vermedi")
		}
		if resp != "" {
			return json.RawMessage(resp), nil
		}
		return json.RawMessage(`{"encoder":"h264_qsv","width":1920,"height":1080}`), nil
	case "screen.monitors":
		return json.RawMessage(`{"monitors":[{"index":0,"name":"D1","x":0,"y":0,"width":1920,"height":1080,"primary":true}]}`), nil
	}
	return json.RawMessage(`{}`), nil
}

func (f *fakeHelperProc) Notify(method string, params any) error {
	b, _ := json.Marshal(params)
	f.mu.Lock()
	f.notifies = append(f.notifies, method+" "+string(b))
	f.mu.Unlock()
	return nil
}

// Close: servis kontrol borusunu kapattı → yardımcı çıkar.
func (f *fakeHelperProc) Close() error { f.quit(); return nil }

func (f *fakeHelperProc) snapshot() ([]string, []string, bool) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]string(nil), f.calls...), append([]string(nil), f.notifies...), f.killed
}

type fakeLauncher struct {
	mu       sync.Mutex
	procs    []*fakeHelperProc
	sessions []uint32
	err      error
	failCfg  bool
	cfgResp  string
}

func (l *fakeLauncher) LaunchScreen(ctx context.Context, sessionID uint32) (*Launched, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.sessions = append(l.sessions, sessionID)
	if l.err != nil {
		return nil, l.err
	}
	pr, pw := io.Pipe()
	p := &fakeHelperProc{exit: make(chan struct{}), media: ipc.NewMediaWriter(pw), pw: pw, failCfg: l.failCfg, cfgResp: l.cfgResp}
	l.procs = append(l.procs, p)
	go func() { // video: 30 fps
		t := time.NewTicker(33 * time.Millisecond)
		defer t.Stop()
		for i := 0; ; i++ {
			select {
			case <-p.exit:
				return
			case <-t.C:
			}
			if err := p.media.WriteVideo(nalStream(i%30 + 1)[len(nalStream(i%30)):]); err != nil {
				return
			}
		}
	}()
	return &Launched{Control: p, Media: &pipeSource{r: ipc.NewMediaReader(pr), c: pr}, Proc: p}, nil
}

func (l *fakeLauncher) last() *fakeHelperProc {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.procs[len(l.procs)-1]
}

type pipeSource struct {
	r *ipc.MediaReader
	c io.Closer
}

func (p *pipeSource) Next() (byte, []byte, error) { return p.r.Next() }
func (p *pipeSource) Close() error                { return p.c.Close() }

// fakeUserHelper: kullanıcı oturumundaki rc-session (gösterge).
type fakeUserHelper struct {
	mu      sync.Mutex
	calls   []string
	confirm func(ctx context.Context) (json.RawMessage, error)
	slowOn  time.Duration // göstergeyi açma çağrısı bu kadar sürer
}

func (u *fakeUserHelper) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	b, _ := json.Marshal(params)
	u.mu.Lock()
	confirm, slow := u.confirm, u.slowOn
	u.mu.Unlock()
	if method == "screen.indicator" && slow > 0 && strings.Contains(string(b), `"active":true`) {
		time.Sleep(slow) // kayıt etki sırasını yansıtır: yavaş açma, sonra gelen kapamadan sonra işlenir
	}
	u.mu.Lock()
	u.calls = append(u.calls, method+" "+string(b))
	u.mu.Unlock()
	if method == "screen.confirm" && confirm != nil {
		return confirm(ctx)
	}
	return json.RawMessage(`{}`), nil
}

func (u *fakeUserHelper) snapshot() []string {
	u.mu.Lock()
	defer u.mu.Unlock()
	return append([]string(nil), u.calls...)
}

type fakeOwner struct {
	mu       sync.Mutex
	events   []string
	elevated bool
	touches  int
	guest    bool
	elevate  func(ctx context.Context, password *string) error
}

func (o *fakeOwner) Elevate(ctx context.Context, password *string) error {
	if o.elevate != nil {
		if err := o.elevate(ctx, password); err != nil {
			return err
		}
	}
	o.set(true)
	return nil
}
func (o *fakeOwner) set(v bool) { o.mu.Lock(); o.elevated = v; o.mu.Unlock() }
func (o *fakeOwner) Elevated() bool {
	o.mu.Lock()
	defer o.mu.Unlock()
	return o.elevated
}
func (o *fakeOwner) Touch()         { o.mu.Lock(); o.touches++; o.mu.Unlock() }
func (o *fakeOwner) ViewOnly() bool { o.mu.Lock(); defer o.mu.Unlock(); return o.guest }

func (o *fakeOwner) Name() string { return "Telefon" }
func (o *fakeOwner) SendEvent(name string, data any) {
	b, _ := json.Marshal(data)
	o.mu.Lock()
	o.events = append(o.events, name+" "+string(b))
	o.mu.Unlock()
}
func (o *fakeOwner) snapshot() []string {
	o.mu.Lock()
	defer o.mu.Unlock()
	return append([]string(nil), o.events...)
}

type mrig struct {
	m       *Manager
	l       *fakeLauncher
	user    *fakeUserHelper
	session uint32
	smu     sync.Mutex
}

func newManagerRig(t *testing.T) *mrig {
	t.Helper()
	r := &mrig{l: &fakeLauncher{}, user: &fakeUserHelper{}, session: 2}
	r.m = NewManager(ManagerDeps{
		Launcher:       r.l,
		Available:      func() bool { return true },
		ConsoleSession: func() (uint32, bool) { r.smu.Lock(); defer r.smu.Unlock(); return r.session, true },
		UserHelper:     func() UserHelper { return r.user },
		StopWait:       300 * time.Millisecond,
	})
	t.Cleanup(func() { r.m.StopAll() })
	return r
}

func waitEvent(t *testing.T, o *fakeOwner, want string) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		for _, e := range o.snapshot() {
			if e == want {
				return
			}
		}
		time.Sleep(5 * time.Millisecond)
	}
	t.Fatalf("olay gelmedi: %s (gelenler %v)", want, o.snapshot())
}

func waitExit(t *testing.T, p *fakeHelperProc) {
	t.Helper()
	select {
	case <-p.exit:
	case <-time.After(3 * time.Second):
		t.Fatal("yardımcı süreci kapanmadı")
	}
}

func TestStartStreamsAndStops(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	res, err := r.m.Start(context.Background(), owner, 0, capture.Medium, false)
	if err != nil {
		t.Fatal(err)
	}
	if res.Encoder != "h264_qsv" || res.Width != 1920 || res.Height != 1080 || res.FPS != 30 {
		t.Fatalf("sonuç = %+v", res)
	}
	p := r.l.last()
	calls, _, _ := p.snapshot()
	if len(calls) == 0 || calls[0] != `screen.configure {"monitor":0,"quality":"medium"}` {
		t.Fatalf("yardımcı çağrıları = %v", calls)
	}
	if u := r.user.snapshot(); len(u) != 1 || u[0] != `screen.indicator {"active":true,"viewer":"Telefon"}` {
		t.Fatalf("gösterge = %v", u)
	}

	c := newClient(t)
	if err := c.pc.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeOffer, SDP: res.SDP}); err != nil {
		t.Fatal(err)
	}
	ans, _ := c.pc.CreateAnswer(nil)
	done := webrtc.GatheringCompletePromise(c.pc)
	_ = c.pc.SetLocalDescription(ans)
	<-done
	if err := r.m.Answer(owner, c.pc.LocalDescription().SDP); err != nil {
		t.Fatal(err)
	}
	select {
	case <-c.rtp:
	case <-time.After(5 * time.Second):
		t.Fatal("RTP gelmedi")
	}
	// Giriş DataChannel'dan yardımcıya bildirim olarak gider; bozuk mesaj iletilmez.
	var dc *webrtc.DataChannel
	select {
	case dc = <-c.dc:
	case <-time.After(5 * time.Second):
		t.Fatal("DataChannel açılmadı")
	}
	_ = dc.SendText(`bozuk`)
	_ = dc.SendText(`{"t":"key","code":"KeyA","down":true}`)
	deadline := time.Now().Add(3 * time.Second)
	for {
		_, n, _ := p.snapshot()
		if len(n) == 1 && n[0] == `screen.input {"t":"key","code":"KeyA","down":true}` {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("bildirimler = %v", n)
		}
		time.Sleep(5 * time.Millisecond)
	}

	if err := r.m.Stop(owner); err != nil {
		t.Fatal(err)
	}
	waitExit(t, p)
	waitEvent(t, owner, `screen.stopped {"reason":"client"}`)
	if u := r.user.snapshot(); u[len(u)-1] != `screen.indicator {"active":false,"viewer":"Telefon"}` {
		t.Fatalf("gösterge kapanmadı: %v", u)
	}
	if r.m.Active() {
		t.Fatal("yayın hâlâ etkin")
	}
	if err := r.m.Stop(owner); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("ikinci Stop = %v", err)
	}
}

func TestSecondStartBusy(t *testing.T) {
	r := newManagerRig(t)
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); !errors.Is(err, ErrBusy) {
		t.Fatalf("err = %v, want ErrBusy", err)
	}
}

func TestOwnerDisconnectStops(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	r.m.ConnClosed(&fakeOwner{}) // başkası: etkisiz
	if !r.m.Active() {
		t.Fatal("başka bağlantı yayını durdurdu")
	}
	r.m.ConnClosed(owner)
	waitExit(t, r.l.last())
	if r.m.Active() {
		t.Fatal("yayın durmadı")
	}
	// Yeni yayın busy almaz.
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err != nil {
		t.Fatalf("yeni yayın: %v", err)
	}
}

func TestSessionChangeStops(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	r.m.SessionChanged() // aynı oturum: etkisiz
	if !r.m.Active() {
		t.Fatal("aynı oturumda durdu")
	}
	r.smu.Lock()
	r.session = 3
	r.smu.Unlock()
	r.m.SessionChanged()
	waitEvent(t, owner, `screen.stopped {"reason":"session_change"}`)
	waitExit(t, r.l.last())
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	if s := r.l.sessions; s[len(s)-1] != 3 {
		t.Fatalf("yeni yayın oturumu = %v", s)
	}
}

func TestHelperExitStops(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	r.l.last().quit() // yardımcı kendiliğinden çıktı
	waitEvent(t, owner, `screen.stopped {"reason":"helper_exit"}`)
	if r.m.Active() {
		t.Fatal("yayın durmadı")
	}
}

func TestHelperEventsReachOwner(t *testing.T) {
	r := newManagerRig(t)
	r.m.d.ElevationMethod = func() string { return "prompt" }
	owner := &fakeOwner{}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	p := r.l.last()
	_ = p.media.WriteEvent("desktopChanged", map[string]bool{"secure": true})
	_ = p.media.WriteEvent("elevationRequired", map[string]string{"reason": "secure_desktop"})
	_ = p.media.WriteEvent("encoderFailed", map[string]string{"encoder": "h264_nvenc", "message": "x"})
	waitEvent(t, owner, `screen.desktopChanged {"secure":true}`)
	waitEvent(t, owner, `screen.elevationRequired {"method":"prompt","reason":"secure_desktop"}`)
	for _, e := range owner.snapshot() {
		if len(e) >= 20 && e[:20] == "screen.encoderFailed" {
			t.Fatal("encoderFailed kumandaya gitmemeli")
		}
	}
}

func TestLaunchFailureCleansUp(t *testing.T) {
	r := newManagerRig(t)
	r.l.err = errors.New("CreateProcessAsUser")
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err == nil {
		t.Fatal("hata bekleniyordu")
	}
	r.l.err = nil
	r.l.failCfg = true
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err == nil {
		t.Fatal("configure hatası bekleniyordu")
	}
	waitExit(t, r.l.last())
	if len(r.user.snapshot()) != 0 {
		t.Fatalf("gösterge açıldı: %v", r.user.snapshot())
	}
	if r.m.Active() {
		t.Fatal("yayın etkin kaldı")
	}
	r.l.failCfg = false
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err != nil {
		t.Fatalf("sonraki yayın: %v", err)
	}
}

func TestAnswerAndConfigureRequireOwnerStream(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	if err := r.m.Answer(owner, "x"); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("Answer = %v", err)
	}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	if err := r.m.Answer(&fakeOwner{}, "x"); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("başkasının Answer'ı = %v", err)
	}
	if err := r.m.Answer(owner, "bozuk"); !errors.Is(err, ErrBadSDP) {
		t.Fatalf("bozuk SDP = %v", err)
	}
	q := capture.High
	res, err := r.m.Configure(context.Background(), owner, nil, &q)
	if err != nil || res.Encoder != "h264_qsv" {
		t.Fatalf("Configure = %+v, %v", res, err)
	}
	calls, _, _ := r.l.last().snapshot()
	if calls[len(calls)-1] != `screen.configure {"monitor":0,"quality":"high"}` {
		t.Fatalf("çağrılar = %v", calls)
	}
}

func TestMonitorsFromUserHelperWhenIdle(t *testing.T) {
	r := newManagerRig(t)
	if _, err := r.m.Monitors(context.Background()); err != nil {
		t.Fatal(err)
	}
	if u := r.user.snapshot(); len(u) != 1 || u[0] != "screen.monitors {}" {
		t.Fatalf("kullanıcı yardımcısı çağrıları = %v", u)
	}
	r.m.d.UserHelper = func() UserHelper { return nil }
	raw, err := r.m.Monitors(context.Background())
	if err != nil || string(raw) != `{"monitors":[{"index":0,"name":"","x":0,"y":0,"width":0,"height":0,"primary":true}]}` {
		t.Fatalf("oturumsuz monitörler = %s, %v", raw, err)
	}
}

// PC kilitli / UAC / ekran kapalı: yardımcı henüz yakalamıyor (kodlayıcı boş). Yayın yine başlar;
// güvenli masaüstü isteği kumandaya ulaşır, onay sonrası görüntü gelir.
func TestStartSucceedsWhileCapturePending(t *testing.T) {
	r := newManagerRig(t)
	r.l.cfgResp = `{"encoder":"","width":1920,"height":1080}`
	owner := &fakeOwner{}
	res, err := r.m.Start(context.Background(), owner, 0, capture.Low, false)
	if err != nil {
		t.Fatalf("Start: %v", err)
	}
	if res.Encoder != "" || res.Width != 1920 {
		t.Fatalf("sonuç = %+v", res)
	}
	_ = r.l.last().media.WriteEvent("elevationRequired", map[string]string{"reason": "secure_desktop"})
	waitEvent(t, owner, `screen.elevationRequired {"method":"password","reason":"secure_desktop"}`)
	if !r.m.Active() {
		t.Fatal("yayın etkin değil")
	}
}

// Hiçbir kodlayıcı açılamadıysa yardımcı noEncoder bildirir → ErrNoEncoder.
func TestStartFailsWhenNoEncoder(t *testing.T) {
	r := newManagerRig(t)
	r.l.cfgResp = `{"encoder":"","width":1920,"height":1080,"noEncoder":true}`
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); !errors.Is(err, ErrNoEncoder) {
		t.Fatalf("err = %v", err)
	}
	waitExit(t, r.l.last())
}

// Yardımcı yayın kurulur kurulmaz çıkarsa gösterge açık kalmamalı (son çağrı active:false).
func TestIndicatorOffWhenHelperExitsImmediately(t *testing.T) {
	r := newManagerRig(t)
	r.user.slowOn = 100 * time.Millisecond
	r.m.beforePublish = func() { r.l.last().quit() }
	_, _ = r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false)
	deadline := time.Now().Add(3 * time.Second)
	for {
		calls := r.user.snapshot()
		if len(calls) > 0 && !r.m.Active() {
			last := calls[len(calls)-1]
			if strings.Contains(last, `"active":false`) {
				break
			}
			if time.Now().After(deadline) {
				t.Fatalf("gösterge açık kaldı: %v", calls)
			}
		} else if time.Now().After(deadline) {
			t.Fatalf("gösterge çağrıları = %v", calls)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

// Sahibin bağlantısı başlatma sürerken koparsa yayın kurulmaz; yardımcı kapanır, yeni yayın busy almaz.
func TestConnClosedDuringStartAborts(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	r.m.beforePublish = func() { r.m.ConnClosed(owner) }
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err == nil {
		t.Fatal("başlatma iptal edilmeliydi")
	}
	waitExit(t, r.l.last())
	if r.m.Active() {
		t.Fatal("sahipsiz yayın kaldı")
	}
	r.m.beforePublish = nil
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err != nil {
		t.Fatalf("yeni yayın: %v", err)
	}
}

// ICE `disconnected` (Wi-Fi koptu): `failed`'ı (~10 sn) beklemeden basılı tuşlar bırakılır,
// yayın sürer (bağlantı geri gelebilir).
func TestICEDisconnectedReleasesKeys(t *testing.T) {
	r := newManagerRig(t)
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	r.m.mu.Lock()
	a := r.m.cur
	r.m.mu.Unlock()
	r.m.onState(a, webrtc.PeerConnectionStateDisconnected)
	_, notifies, _ := r.l.last().snapshot()
	if !slices.Contains(notifies, `screen.input {"t":"releaseAll"}`) {
		t.Fatalf("releaseAll gönderilmedi: %v", notifies)
	}
	if !r.m.Active() {
		t.Fatal("disconnected yayını durdurdu")
	}
}

func TestSendSasOnlyOwnerAndAllowed(t *testing.T) {
	r := newManagerRig(t)
	allow, sent := false, 0
	r.m.d.AllowSas = func() bool { return allow }
	r.m.d.SendSas = func() error { sent++; return nil }
	owner := &fakeOwner{}
	if err := r.m.SendSas(owner); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("yayın yokken: %v", err)
	}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	allow = true
	if err := r.m.SendSas(&fakeOwner{}); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("başka kumanda: %v", err)
	}
	allow = false
	if err := r.m.SendSas(owner); !errors.Is(err, ErrSasNotAllowed) {
		t.Fatalf("izinsiz: %v", err)
	}
	if sent != 0 {
		t.Fatal("izinsiz gönderildi")
	}
	allow = true
	if err := r.m.SendSas(owner); err != nil || sent != 1 {
		t.Fatalf("izinli: err=%v sent=%d", err, sent)
	}
}

func TestCursorReachesOnlyOwner(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	if err := r.m.Cursor(context.Background(), owner, true); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("yayın yokken Cursor = %v", err)
	}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	if err := r.m.Cursor(context.Background(), &fakeOwner{}, true); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("başkasının Cursor'ı = %v", err)
	}
	if err := r.m.Cursor(context.Background(), owner, true); err != nil {
		t.Fatal(err)
	}
	p := r.l.last()
	if calls, _, _ := p.snapshot(); calls[len(calls)-1] != `screen.cursor {"active":true}` {
		t.Fatalf("çağrılar = %v", calls)
	}
	_ = p.media.WriteEvent("cursor", map[string]any{"monitor": 1, "x": 0.5, "y": 0.25})
	waitEvent(t, owner, `screen.cursor {"monitor":1,"x":0.5,"y":0.25}`)
}
