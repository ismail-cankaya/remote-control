package screen

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"sync"
	"sync/atomic"
	"time"

	"github.com/pion/webrtc/v4"

	"remotecontrol/windows-agent/internal/screen/capture"
	"remotecontrol/windows-agent/internal/screen/input"
)

// Yöneticinin hataları; sunucu bunları protokol kodlarına eşler (protocol/README.md §5.10).
var (
	ErrBusy         = errors.New("screen: başka bir yayın sürüyor")
	ErrNotStreaming = errors.New("screen: yayın yok")
	ErrUnsupported  = errors.New("screen: FFmpeg yok")
	ErrNoConsole    = errors.New("screen: konsol oturumu yok")
	ErrNoEncoder    = errors.New("screen: hiçbir kodlayıcı açılmadı")
	// ErrIndicatorNotAllowed: göstergesiz (yönetici) bağlantıya PC'de izin verilmemiş (ADR-0029).
	ErrIndicatorNotAllowed = errors.New("screen: PC göstergeyi gizlemeye izin vermiyor")
	// ErrSasNotAllowed: PC'de uzaktan Ctrl+Alt+Del izni kapalı (ADR-0035).
	ErrSasNotAllowed = errors.New("screen: PC uzaktan Ctrl+Alt+Del'e izin vermiyor")
)

// Control, ekran yardımcısının kontrol borusudur (ipc.Conn uyar).
type Control interface {
	Call(ctx context.Context, method string, params any) (json.RawMessage, error)
	Notify(method string, params any) error
	Close() error
}

// MediaSource, ekran yardımcısının medya borusudur (ipc.MediaReader uyar).
type MediaSource interface {
	Source
	Close() error
}

// HelperProcess, başlatılmış ekran yardımcısı sürecidir (session.Process uyar).
type HelperProcess interface {
	PID() uint32
	Wait() error
	Kill() error
}

// Launched, bağlantıları PID ile doğrulanmış ekran yardımcısıdır.
type Launched struct {
	Control Control
	Media   MediaSource
	Proc    HelperProcess
}

// Launcher, ekran yardımcısını konsol oturumunda SYSTEM belirteciyle başlatır, iki boruyu
// açar ve yardımcının bağlanmasını bekler. Hata yolunda kendi açtıklarını kapatır.
type Launcher interface {
	LaunchScreen(ctx context.Context, sessionID uint32) (*Launched, error)
}

// UserHelper, kullanıcı oturumundaki rc-session'dır (gösterge ve boşta monitör listesi).
type UserHelper interface {
	Call(ctx context.Context, method string, params any) (json.RawMessage, error)
}

// Owner, yayını açan kumanda bağlantısıdır.
type Owner interface {
	Name() string
	SendEvent(name string, data any)
	// Yönetici Modu (ADR-0063): açar, açık mı, kumandadan gerçek giriş geldi.
	Elevate(ctx context.Context, password *string) error
	Elevated() bool
	Touch()
	// ViewOnly: misafir (ADR-0097); fare ve klavye girişi işlenmez.
	ViewOnly() bool
}

// ManagerDeps, yöneticinin bağımlılıklarıdır. Sıfır süreler varsayılan alır.
type ManagerDeps struct {
	Launcher        Launcher
	Available       func() bool           // FFmpeg var mı
	ConsoleSession  func() (uint32, bool) // konsol oturumu (kullanıcı girmemiş olabilir)
	UserHelper      func() UserHelper     // nil dönebilir
	ElevationMethod func() string         // "password" | "prompt"; nil → "password"
	// AllowHiddenIndicator: yönetici onaylı yayında göstergenin gizlenmesine PC'de izin var mı
	// (ADR-0029); nil → hayır.
	AllowHiddenIndicator func() bool
	// AllowSas: uzaktan Ctrl+Alt+Del'e PC'de izin var mı; nil → hayır. SendSas onu gönderir.
	AllowSas      func() bool
	SendSas       func() error
	Log           *slog.Logger
	StopWait      time.Duration // yardımcının çıkmasını bekleme (3 sn), sonra Kill
	CallTimeout   time.Duration // screen.configure (10 sn)
	AnswerTimeout time.Duration // teklif sonrası bağlantı kurulma sınırı (15 sn; sahipsiz yayın en geç bu kadar yaşar)

	PromptTimeout time.Duration // PC'de onay sorusu (60 sn)
}

// StartResult, screen.start sonucudur.
type StartResult struct {
	SDP     string `json:"sdp"`
	Encoder string `json:"encoder"`
	Width   int    `json:"width"`
	Height  int    `json:"height"`
	FPS     int    `json:"fps"`
}

// ConfigureResult, screen.configure sonucudur.
// Encoder boşsa yakalama henüz başlamadı (güvenli masaüstü onaysız, ekran kapalı): yayın kurulur,
// görüntü sonra gelir. NoEncoder: hiçbir kodlayıcı açılamadı (hata).
type ConfigureResult struct {
	Encoder   string `json:"encoder"`
	Width     int    `json:"width"`
	Height    int    `json:"height"`
	NoEncoder bool   `json:"noEncoder,omitempty"`
}

type active struct {
	owner     Owner
	l         *Launched
	stream    *Stream
	sessionID uint32
	exited    chan struct{}

	mu        sync.Mutex
	monitor   int
	quality   capture.Quality
	connected bool
	approved  bool // yönetici kontrolü yardımcıya uygulandı
	// hideIndicator: "yönetici olarak bağlan" — onaydan sonra gösterge kapanır (ADR-0029).
	hideIndicator bool
	recording     bool // izleyen kaydediyor: gösterge gizlenemez (ADR-0096)

	elevMu sync.Mutex // SyncElevation sıraya girer; mu'dan önce alınır
}

// Manager, tek ekran yayınını yönetir.
type Manager struct {
	d ManagerDeps

	mu       sync.Mutex
	cur      *active
	starting bool
	// startOwner: başlatma süren yayının sahibi; bağlantısı koparsa startAborted olur ve
	// yayın m.cur'a yazılmadan kapatılır.
	startOwner   Owner
	startAborted bool

	// prompts: PC'de açık onay sorusu. Soru izlenen masaüstündedir; kumandanın girişi
	// iletilmez, yoksa kumanda kendi isteğine "Evet" diyebilirdi.
	prompts atomic.Int32
	watched atomic.Bool // görüşme sürüyor: gösterge gizlenemez

	beforePublish func() // test kancası: yayın m.cur'a yazılmadan hemen önce
}

// NewManager oluşturur.
func NewManager(d ManagerDeps) *Manager {
	if d.Log == nil {
		d.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	if d.StopWait <= 0 {
		d.StopWait = 3 * time.Second
	}
	if d.CallTimeout <= 0 {
		d.CallTimeout = 10 * time.Second
	}
	if d.AnswerTimeout <= 0 {
		d.AnswerTimeout = 15 * time.Second
	}
	return &Manager{d: d}
}

// Available, yayının mümkün olup olmadığıdır (FFmpeg dosyası var mı).
func (m *Manager) Available() bool { return m.d.Available == nil || m.d.Available() }

// Active, bir yayın sürüyor mu.
func (m *Manager) Active() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.cur != nil
}

func (m *Manager) elevationMethod() string {
	if m.d.ElevationMethod == nil {
		return "password"
	}
	return m.d.ElevationMethod()
}

func (m *Manager) userHelper() UserHelper {
	if m.d.UserHelper == nil {
		return nil
	}
	return m.d.UserHelper()
}

// Start yayını açar: yardımcıyı başlatır, yakalamayı yapılandırır ve WebRTC teklifini döner.
// hideIndicator ("yönetici olarak bağlan", ADR-0029): PC'de izin yoksa ErrIndicatorNotAllowed.
// İzin varsa gösterge yine açılır, sahibine hemen admin_session onay isteği gider; onaydan sonra
// gösterge kapanır.
func (m *Manager) Start(ctx context.Context, owner Owner, monitor int, q capture.Quality, hideIndicator bool) (StartResult, error) {
	if hideIndicator && (m.d.AllowHiddenIndicator == nil || !m.d.AllowHiddenIndicator()) {
		return StartResult{}, ErrIndicatorNotAllowed
	}
	if !m.Available() {
		return StartResult{}, ErrUnsupported
	}
	m.mu.Lock()
	if m.cur != nil || m.starting {
		m.mu.Unlock()
		return StartResult{}, ErrBusy
	}
	m.starting, m.startOwner, m.startAborted = true, owner, false
	m.mu.Unlock()
	defer func() {
		m.mu.Lock()
		m.starting, m.startOwner, m.startAborted = false, nil, false
		m.mu.Unlock()
	}()

	sid, ok := m.d.ConsoleSession()
	if !ok {
		return StartResult{}, ErrNoConsole
	}
	l, err := m.d.Launcher.LaunchScreen(ctx, sid)
	if err != nil {
		m.d.Log.Error("ekran yardımcısı başlatılamadı", "err", err)
		return StartResult{}, fmt.Errorf("ekran yardımcısı başlatılamadı: %w", err)
	}
	a := &active{owner: owner, l: l, sessionID: sid, exited: make(chan struct{}), monitor: monitor, quality: q, hideIndicator: hideIndicator}
	go func() {
		_ = l.Proc.Wait()
		close(a.exited)
	}()
	fail := func(err error) (StartResult, error) {
		if a.stream != nil {
			_ = a.stream.Close()
		}
		m.shutdownHelper(a)
		return StartResult{}, err
	}

	cfg, err := m.configure(ctx, a, monitor, q)
	if err != nil {
		return fail(err)
	}
	a.stream, err = NewStream(StreamConfig{
		OnInput:       func(b []byte) { m.onInput(a, b) },
		OnState:       func(st webrtc.PeerConnectionState) { m.onState(a, st) },
		OnHelperEvent: func(name string, data json.RawMessage) { m.onHelperEvent(a, name, data) },
	})
	if err != nil {
		return fail(err)
	}
	sdp, err := a.stream.Offer()
	if err != nil {
		return fail(err)
	}
	if ctx.Err() != nil {
		return fail(ctx.Err())
	}
	if m.beforePublish != nil {
		m.beforePublish()
	}

	// Gösterge yayın görünür olmadan açılır: yardımcı hemen çıksa da kapanış açılıştan sonra gelir.
	m.indicator(true, owner.Name())
	m.mu.Lock()
	if m.startAborted || ctx.Err() != nil {
		m.mu.Unlock()
		m.indicator(false, owner.Name())
		return fail(ErrNotStreaming)
	}
	m.cur = a
	m.mu.Unlock()
	go a.stream.Pump(l.Media)
	if owner.Elevated() { // Yönetici Modu zaten açık: parola sorulmaz
		m.syncLater()
	} else if hideIndicator {
		owner.SendEvent("screen.elevationRequired", map[string]string{"reason": "admin_session", "method": m.elevationMethod()})
	}
	go func() {
		<-a.exited
		m.stopActive(a, "helper_exit")
	}()
	time.AfterFunc(m.d.AnswerTimeout, func() {
		a.mu.Lock()
		ok := a.connected
		a.mu.Unlock()
		if !ok {
			m.stopActive(a, "ice")
		}
	})
	m.d.Log.Info("ekran yayını başladı", "viewer", owner.Name(), "monitor", monitor, "quality", q, "encoder", cfg.Encoder, "helperPid", l.Proc.PID())
	return StartResult{SDP: sdp, Encoder: cfg.Encoder, Width: cfg.Width, Height: cfg.Height, FPS: 30}, nil
}

func (m *Manager) configure(ctx context.Context, a *active, monitor int, q capture.Quality) (ConfigureResult, error) {
	cctx, cancel := context.WithTimeout(ctx, m.d.CallTimeout)
	defer cancel()
	raw, err := a.l.Control.Call(cctx, "screen.configure", map[string]any{"monitor": monitor, "quality": string(q)})
	if err != nil {
		return ConfigureResult{}, fmt.Errorf("screen.configure: %w", err)
	}
	var res ConfigureResult
	if err := json.Unmarshal(raw, &res); err != nil {
		return ConfigureResult{}, fmt.Errorf("screen.configure yanıtı: %w", err)
	}
	if res.NoEncoder {
		return ConfigureResult{}, ErrNoEncoder
	}
	return res, nil
}

// owned, owner'ın açtığı yayını döner.
func (m *Manager) owned(owner Owner) (*active, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.cur == nil || m.cur.owner != owner {
		return nil, ErrNotStreaming
	}
	return m.cur, nil
}

// Answer kumandanın SDP cevabını uygular.
func (m *Manager) Answer(owner Owner, sdp string) error {
	a, err := m.owned(owner)
	if err != nil {
		return err
	}
	return a.stream.Answer(sdp)
}

// Configure monitörü ya da kaliteyi değiştirir; nil alan değişmez.
func (m *Manager) Configure(ctx context.Context, owner Owner, monitor *int, q *capture.Quality) (ConfigureResult, error) {
	a, err := m.owned(owner)
	if err != nil {
		return ConfigureResult{}, err
	}
	a.mu.Lock()
	if monitor != nil {
		a.monitor = *monitor
	}
	if q != nil {
		a.quality = *q
	}
	mon, qual := a.monitor, a.quality
	a.mu.Unlock()
	return m.configure(ctx, a, mon, qual)
}

// Monitors monitör listesini döner: yayın varsa ekran yardımcısından, yoksa kullanıcı
// yardımcısından; ikisi de yoksa yalnız birincil monitör (index 0).
func (m *Manager) Monitors(ctx context.Context) (json.RawMessage, error) {
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	cctx, cancel := context.WithTimeout(ctx, m.d.CallTimeout)
	defer cancel()
	if a != nil {
		return a.l.Control.Call(cctx, "screen.monitors", struct{}{})
	}
	if uh := m.userHelper(); uh != nil {
		return uh.Call(cctx, "screen.monitors", struct{}{})
	}
	return json.RawMessage(`{"monitors":[{"index":0,"name":"","x":0,"y":0,"width":0,"height":0,"primary":true}]}`), nil
}

// Cursor, imlecin yerini `screen.cursor` olaylarıyla sahibine göndermeyi açar ya da kapatır
// (ADR-0115). Yayınla birlikte biter.
func (m *Manager) Cursor(ctx context.Context, owner Owner, on bool) error {
	a, err := m.owned(owner)
	if err != nil {
		return err
	}
	cctx, cancel := context.WithTimeout(ctx, m.d.CallTimeout)
	defer cancel()
	_, err = a.l.Control.Call(cctx, "screen.cursor", map[string]bool{"active": on})
	return err
}

// SendSas PC'ye Ctrl+Alt+Del gönderir; yalnız yayının sahibi ve PC'deki izinle.
func (m *Manager) SendSas(owner Owner) error {
	if _, err := m.owned(owner); err != nil {
		return err
	}
	if m.d.AllowSas == nil || m.d.SendSas == nil || !m.d.AllowSas() {
		return ErrSasNotAllowed
	}
	m.d.Log.Info("uzaktan Ctrl+Alt+Del", "viewer", owner.Name())
	return m.d.SendSas()
}

// Stop owner'ın yayınını durdurur.
func (m *Manager) Stop(owner Owner) error {
	a, err := m.owned(owner)
	if err != nil {
		return err
	}
	m.stopActive(a, "client")
	return nil
}

// ConnClosed, kumanda bağlantısı kapanınca çağrılır; o bağlantının yayını durur.
func (m *Manager) ConnClosed(owner Owner) { m.Revoke(owner, "connection") }

// Revoke owner'ın yayınını (başlatılıyorsa da) reason nedeniyle bitirir.
func (m *Manager) Revoke(owner Owner, reason string) {
	m.mu.Lock()
	if m.starting && m.startOwner == owner {
		m.startAborted = true
	}
	m.mu.Unlock()
	if a, err := m.owned(owner); err == nil {
		go m.stopActive(a, reason)
	}
}

// SessionChanged, oturum değişikliğinde çağrılır; konsol oturumu yayınınkinden farklıysa durur.
func (m *Manager) SessionChanged() {
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	if a == nil {
		return
	}
	if sid, ok := m.d.ConsoleSession(); !ok || sid != a.sessionID {
		go m.stopActive(a, "session_change")
	}
}

// StopAll, servis dururken yayını kapatır.
func (m *Manager) StopAll() {
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	if a != nil {
		m.stopActive(a, "error")
	}
}

// stopActive a hâlâ etkin yayınsa onu kapatır; tek sefer çalışır.
func (m *Manager) stopActive(a *active, reason string) {
	m.mu.Lock()
	if m.cur != a {
		m.mu.Unlock()
		return
	}
	m.cur = nil
	m.mu.Unlock()

	_ = a.stream.Close()
	m.shutdownHelper(a)
	a.elevMu.Lock() // süren SyncElevation göstergeyi bundan sonra açmasın
	m.indicator(false, a.owner.Name())
	a.elevMu.Unlock()
	m.d.Log.Info("ekran yayını durdu", "reason", reason)
	if reason != "connection" {
		a.owner.SendEvent("screen.stopped", map[string]string{"reason": reason})
	}
}

// shutdownHelper kontrol borusunu kapatır (yardımcı tuşları bırakıp çıkar), StopWait
// bekler, çıkmadıysa öldürür.
func (m *Manager) shutdownHelper(a *active) {
	_ = a.l.Control.Close()
	select {
	case <-a.exited:
	case <-time.After(m.d.StopWait):
		m.d.Log.Warn("ekran yardımcısı çıkmadı; sonlandırılıyor", "pid", a.l.Proc.PID())
		_ = a.l.Proc.Kill()
	}
	_ = a.l.Media.Close()
}

func (m *Manager) indicator(on bool, viewer string) {
	uh := m.userHelper()
	if uh == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	if _, err := uh.Call(ctx, "screen.indicator", map[string]any{"active": on, "viewer": viewer}); err != nil {
		m.d.Log.Warn("ekran göstergesi güncellenemedi", "err", err)
	}
}

func (m *Manager) onInput(a *active, b []byte) {
	if _, ok := input.Parse(b); !ok {
		return // geçersiz giriş mesajı sessizce düşer (§10)
	}
	if a.owner.ViewOnly() {
		return
	}
	a.mu.Lock() // soru açılırken araya giriş sızmasın
	defer a.mu.Unlock()
	if m.prompts.Load() > 0 {
		return
	}
	a.owner.Touch()
	if err := a.l.Control.Notify("screen.input", json.RawMessage(b)); err != nil {
		m.d.Log.Debug("giriş iletilemedi", "err", err)
	}
}

func (m *Manager) onState(a *active, st webrtc.PeerConnectionState) {
	switch st {
	case webrtc.PeerConnectionStateConnected:
		a.mu.Lock()
		a.connected = true
		a.mu.Unlock()
	case webrtc.PeerConnectionStateDisconnected:
		// Kumanda sustu (Wi-Fi koptu): `failed`'ı (~10 sn) beklemeden basılı tuşlar bırakılır;
		// bağlantı geri gelebileceği için yayın sürer.
		if err := a.l.Control.Notify("screen.input", map[string]string{"t": "releaseAll"}); err != nil {
			m.d.Log.Debug("releaseAll iletilemedi", "err", err)
		}
	case webrtc.PeerConnectionStateFailed, webrtc.PeerConnectionStateClosed:
		go m.stopActive(a, "ice")
	}
}

func (m *Manager) onHelperEvent(a *active, name string, data json.RawMessage) {
	switch name {
	case "cursor":
		a.owner.SendEvent("screen.cursor", data)
	case "desktopChanged":
		a.owner.SendEvent("screen.desktopChanged", data)
	case "elevationRequired":
		if a.owner.Elevated() {
			m.syncLater()
			return
		}
		var d map[string]any
		if json.Unmarshal(data, &d) != nil || d == nil {
			d = map[string]any{}
		}
		d["method"] = m.elevationMethod()
		a.owner.SendEvent("screen.elevationRequired", d)
	default:
		m.d.Log.Info("ekran yardımcısı olayı", "event", name, "data", string(data))
	}
}
