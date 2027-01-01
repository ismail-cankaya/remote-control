// Package screenhelper, `rc-session --screen` ekran yardımcısıdır (ADR-0027, ADR-0028): yayın
// süresince kullanıcı oturumunda SYSTEM belirteciyle çalışır, giriş masaüstünü izler, FFmpeg
// yakalamasını o masaüstünde (yeniden) başlatır ve girişi uygular. Yönetici kontrolü
// onaylanmadıysa güvenli masaüstü görüntüsünü ve yükseltilmiş pencereye girişi keser.
package screenhelper

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"math"
	"runtime"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen/capture"
	"remotecontrol/windows-agent/internal/screen/input"
)

// Monitor, `screen.monitors` girdisidir (sanal masaüstü pikseli; index = ddagrab output_idx).
type Monitor struct {
	Index   int    `json:"index"`
	Name    string `json:"name"`
	X       int    `json:"x"`
	Y       int    `json:"y"`
	Width   int    `json:"width"`
	Height  int    `json:"height"`
	Primary bool   `json:"primary"`
}

// Capturer yakalamayı çalıştırır; ilk baytlarda started(kodlayıcı) çağrılır.
type Capturer interface {
	Run(ctx context.Context, src capture.Source, q capture.Quality, desktop string, out io.Writer, started func(encoder string)) (string, error)
}

// RunnerCapturer, capture.Runner'ı Capturer'a uyarlar.
type RunnerCapturer struct{ R *capture.Runner }

func (c RunnerCapturer) Run(ctx context.Context, src capture.Source, q capture.Quality, desktop string, out io.Writer, started func(string)) (string, error) {
	return c.R.RunNotify(ctx, src, q, desktop, out, started)
}

// Desktops giriş masaüstünü bildirir. Winlogon ve Screen-saver güvenli sayılır.
type Desktops interface {
	Current() (name string, secure bool)
}

// Gate, ön plan penceresinin yükseltilmiş (yönetici) olup olmadığını söyler.
type Gate interface {
	// ForegroundElevated: ön plan penceresi yönetici (High+) bütünlükte.
	ForegroundElevated() bool
	// CursorElevated: imlecin altındaki üst düzey pencere yönetici bütünlükte. SYSTEM'in
	// SendInput'u UIPI'ye takılmaz; arka plandaki yönetici penceresine tıklama ve tekerlek de
	// onaysız gitmemeli.
	CursorElevated() bool
}

// Media, medya borusudur: H.264 baytları (io.Writer) ve yardımcı olayları.
type Media interface {
	io.Writer
	WriteEvent(name string, data any) error
}

// Deps, yardımcının bağımlılıklarıdır.
type Deps struct {
	Capture  Capturer
	Desktops Desktops
	Gate     Gate
	Injector input.Injector
	Media    Media
	Monitors func() ([]Monitor, error)
	// SwitchDesktop, giriş iş parçacığını adı verilen masaüstüne taşır (SetThreadDesktop).
	// Giriş iş parçacığında çağrılır.
	SwitchDesktop func(name string) error
	// Wake, uyuyan ekranı açar: Windows kapalı ekranı yakalatmaz. Giriş iş parçacığında
	// çağrılır. İsteğe bağlı.
	Wake func()
	// Diagnose, ekran düzeninin teşhis satırlarını verir (ekran kartları, çıkışlar, DPI,
	// sanal ekran); screen.configure'da loglanır. İsteğe bağlı.
	Diagnose func() []string
	// Cursor, imlecin fiziksel konumudur (teşhis: tıklama hedefiyle karşılaştırılır). İsteğe bağlı.
	Cursor func() (x, y int, ok bool)
	Poll   time.Duration // masaüstü yoklaması (250 ms)
	Retry  time.Duration // yakalama hatasından sonra bekleme (1 sn)
	Now    func() time.Time
	Log    *slog.Logger
}

// ElevatedWindowEvery, `elevationRequired {elevated_window}` olayının en sık aralığıdır.
const ElevatedWindowEvery = 5 * time.Second

// CursorEvery, kumandaya imleç yerinin en sık gönderilme aralığıdır: saniyede en çok 20 (ADR-0115).
const CursorEvery = 50 * time.Millisecond

// CursorAt, `cursor` olayıdır: imlecin durduğu ekran ve o ekrandaki yeri (0-1).
type CursorAt struct {
	Monitor int     `json:"monitor"`
	X       float64 `json:"x"`
	Y       float64 `json:"y"`
}

// StartWait, `screen.configure`'ın kodlayıcının açılmasını beklediği en uzun süredir.
const StartWait = 5 * time.Second

type config struct {
	monitor Monitor
	quality capture.Quality
}

type capRun struct {
	cancel  context.CancelFunc
	done    chan struct{}
	started chan string
}

// Helper, ekran yardımcısının durumudur.
type Helper struct {
	d      Deps
	mapper *input.Mapper
	inputs chan func()
	ctx    context.Context
	stop   context.CancelFunc
	inDone chan struct{}

	mu             sync.Mutex
	monitors       []Monitor
	cfg            *config
	approved       bool
	desktop        string
	secure         bool
	run            *capRun
	secureNotified bool
	blockReason    string
	lastElevEvent  time.Time
	cursorOn       bool
	lastCursor     *CursorAt // en son gönderilen; nil: ilk yer hemen gider
}

// New yardımcıyı kurar ve giriş iş parçacığını başlatır. Run çağrılmalıdır.
func New(d Deps) *Helper {
	if d.Poll <= 0 {
		d.Poll = 250 * time.Millisecond
	}
	if d.Retry <= 0 {
		d.Retry = time.Second
	}
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.Log == nil {
		d.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	ctx, stop := context.WithCancel(context.Background())
	h := &Helper{d: d, inputs: make(chan func(), 512), ctx: ctx, stop: stop, inDone: make(chan struct{})}
	h.mapper = input.NewMapper(d.Injector, h.currentMonitor)
	h.mapper.Allow = h.allow
	h.desktop, h.secure = d.Desktops.Current()
	go h.inputLoop(h.desktop)
	return h
}

// inputLoop, girişi tek bir OS iş parçacığında uygular (SetThreadDesktop iş parçacığına aittir).
func (h *Helper) inputLoop(desktop string) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	defer close(h.inDone)
	h.switchDesktop(desktop)
	t := time.NewTicker(CursorEvery)
	defer t.Stop()
	for {
		select {
		case f := <-h.inputs:
			f()
		case <-t.C:
			h.sendCursor()
		case <-h.ctx.Done():
			for {
				select {
				case f := <-h.inputs:
					f()
				default:
					if err := h.mapper.ReleaseAll(); err != nil {
						h.d.Log.Warn("basılı tuşlar bırakılamadı", "err", err)
					}
					return
				}
			}
		}
	}
}

// sendCursor, istenmişse ve yer değiştiyse imlecin yerini yollar. Giriş iş parçacığında çağrılır:
// imleç yalnız giriş masaüstüne bağlı iş parçacığından okunur.
func (h *Helper) sendCursor() {
	h.mu.Lock()
	on := h.cursorOn && h.d.Cursor != nil && (!h.secure || h.approved)
	ms, last := h.monitors, h.lastCursor
	h.mu.Unlock()
	if !on {
		return
	}
	x, y, ok := h.d.Cursor()
	if !ok {
		return
	}
	at, ok := locate(ms, x, y)
	if !ok || last != nil && *last == at {
		return
	}
	h.mu.Lock()
	h.lastCursor = &at
	h.mu.Unlock()
	h.event("cursor", at)
}

// locate, fiziksel noktanın ekranını ve oradaki yerini (0-1) bulur.
func locate(ms []Monitor, x, y int) (CursorAt, bool) {
	for _, m := range ms {
		if x >= m.X && y >= m.Y && x < m.X+m.Width && y < m.Y+m.Height {
			return CursorAt{Monitor: m.Index, X: frac(x-m.X, m.Width), Y: frac(y-m.Y, m.Height)}, true
		}
	}
	return CursorAt{}, false
}

// frac, pikselin ortasını 0-1 arasına çevirir; beş basamak 8K ekranda bile pikselden incedir.
func frac(v, size int) float64 {
	return math.Round((float64(v)+0.5)/float64(size)*1e5) / 1e5
}

func (h *Helper) switchDesktop(name string) {
	if err := h.d.SwitchDesktop(name); err != nil {
		h.d.Log.Warn("giriş masaüstü değiştirilemedi", "desktop", name, "err", err)
	}
}

// onInput, f'yi giriş iş parçacığına sıralı olarak verir.
func (h *Helper) onInput(f func()) {
	select {
	case h.inputs <- f:
	case <-h.ctx.Done():
	}
}

// Run masaüstünü yoklar; ctx bitince (kontrol borusu kapandı) basılı tuşları bırakır, yakalamayı
// durdurur ve döner.
func (h *Helper) Run(ctx context.Context) error {
	t := time.NewTicker(h.d.Poll)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			h.shutdown()
			return nil
		case <-t.C:
			h.poll()
		}
	}
}

// shutdown önce girişi kapatır (kuyruk boşalır, basılı tuşlar bırakılır), sonra yakalamayı
// durdurur: FFmpeg'in durması takılır da servis yardımcıyı öldürürse PC'de tuş basılı kalmaz.
func (h *Helper) shutdown() {
	h.stop()
	<-h.inDone
	h.mu.Lock()
	h.stopCaptureLocked()
	h.mu.Unlock()
}

func (h *Helper) poll() {
	name, secure := h.d.Desktops.Current()
	h.mu.Lock()
	defer h.mu.Unlock()
	if name == h.desktop {
		return
	}
	h.d.Log.Info("giriş masaüstü değişti", "from", h.desktop, "to", name, "secure", secure)
	h.stopCaptureLocked()
	h.desktop, h.secure = name, secure
	if !secure {
		h.secureNotified = false
	}
	h.onInputLocked(func() { h.switchDesktop(name) })
	h.event("desktopChanged", map[string]bool{"secure": secure})
	h.ensureCaptureLocked()
}

// onInputLocked: mu tutulurken giriş kuyruğuna ekler (kuyruk doluysa ayrı goroutine'de bekler).
func (h *Helper) onInputLocked(f func()) {
	select {
	case h.inputs <- f:
	default:
		go h.onInput(f)
	}
}

func (h *Helper) event(name string, data any) {
	if err := h.d.Media.WriteEvent(name, data); err != nil {
		h.d.Log.Warn("yardımcı olayı yazılamadı", "event", name, "err", err)
	}
}

// ensureCaptureLocked, yapılandırılmışsa ve izin varsa yakalamayı başlatır.
func (h *Helper) ensureCaptureLocked() {
	if h.cfg == nil || h.run != nil {
		return
	}
	if h.secure && !h.approved {
		if !h.secureNotified {
			h.secureNotified = true
			h.event("elevationRequired", map[string]string{"reason": "secure_desktop"})
		}
		return
	}
	cctx, cancel := context.WithCancel(h.ctx)
	r := &capRun{cancel: cancel, done: make(chan struct{}), started: make(chan string, 1)}
	h.run = r
	cfg, desktop := *h.cfg, `winsta0\`+h.desktop
	m := cfg.monitor
	src := capture.Source{Index: m.Index, X: m.X, Y: m.Y, Width: m.Width, Height: m.Height}
	go func() {
		defer close(r.done)
		for cctx.Err() == nil {
			enc, err := h.d.Capture.Run(cctx, src, cfg.quality, desktop, h.d.Media, func(e string) {
				select {
				case r.started <- e:
				default:
				}
			})
			if cctx.Err() != nil {
				return
			}
			h.d.Log.Warn("yakalama durdu, yeniden denenecek", "encoder", enc, "err", err, "desktop", desktop)
			if errors.Is(err, capture.ErrRestored) {
				continue
			}
			if errors.Is(err, capture.ErrCapture) && h.d.Wake != nil {
				h.onInput(h.d.Wake)
			}
			wait := h.d.Retry
			if errors.Is(err, capture.ErrNoEncoder) {
				wait *= 10 // hiçbir kodlayıcı açılmadı: olay yağmuru olmasın
				select {   // configure beklemesin: hiçbir kodlayıcı yok
				case r.started <- noEncoderMark:
				default:
				}
			}
			// Yakalama hatası (ekran kapalı, masaüstü erişimi yok): configure StartWait'e kadar
			// yeniden denemeleri bekler; süre dolarsa yayın görüntüsüz kurulur, görüntü sonra gelir.
			select {
			case <-cctx.Done():
				return
			case <-time.After(wait):
			}
		}
	}()
}

func (h *Helper) stopCaptureLocked() {
	if h.run == nil {
		return
	}
	h.run.cancel()
	<-h.run.done
	h.run = nil
}

func (h *Helper) currentMonitor() input.Monitor {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.cfg == nil {
		return input.Monitor{}
	}
	m := h.cfg.monitor
	return input.Monitor{X: m.X, Y: m.Y, W: m.Width, H: m.Height}
}

// allow, Mapper'ın giriş kapısıdır (giriş iş parçacığında çağrılır).
func (h *Helper) allow(e input.Event) bool {
	h.mu.Lock()
	approved, secure := h.approved, h.secure
	h.mu.Unlock()
	if approved {
		return true
	}
	if secure {
		h.setBlock("secure_desktop")
		return false
	}
	if h.d.Gate.ForegroundElevated() {
		h.setBlock("elevated_window")
		return false
	}
	pointer := e.Type == input.TypeWheel || (e.Type == input.TypeButton && e.Down)
	if pointer && h.d.Gate.CursorElevated() {
		h.setBlock("elevated_window")
		return false
	}
	return true
}

func (h *Helper) setBlock(reason string) {
	h.mu.Lock()
	h.blockReason = reason
	h.mu.Unlock()
}

func (h *Helper) applyInput(e input.Event) {
	err := h.mapper.Apply(e)
	if err != nil {
		h.d.Log.Warn("giriş uygulanamadı", "t", e.Type, "err", err)
	}
	if !h.mapper.Blocked() {
		if e.Type == input.TypeButton {
			h.logButton(e, err)
		}
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.blockReason != "elevated_window" {
		return // güvenli masaüstü olayı yakalama tarafında bir kez verilir
	}
	now := h.d.Now()
	if !h.lastElevEvent.IsZero() && now.Sub(h.lastElevEvent) < ElevatedWindowEvery {
		return
	}
	h.lastElevEvent = now
	h.event("elevationRequired", map[string]string{"reason": "elevated_window"})
}

// logButton, uygulanan düğme olayını son hareket hedefi ve gerçek imleç konumuyla loglar
// (teşhis: tıklama kayması).
func (h *Helper) logButton(e input.Event, err error) {
	target, cursor := "-", "-"
	if x, y, ok := h.mapper.LastTarget(); ok {
		target = fmt.Sprintf("%d,%d", x, y)
	}
	if h.d.Cursor != nil {
		if x, y, ok := h.d.Cursor(); ok {
			cursor = fmt.Sprintf("%d,%d", x, y)
		}
	}
	attrs := []any{"b", e.B, "down", e.Down, "target", target, "cursor", cursor}
	if err != nil {
		attrs = append(attrs, "err", err)
	}
	h.d.Log.Info("tıklama", attrs...)
}

func (h *Helper) logDisplay(mon Monitor, ms []Monitor) {
	h.d.Log.Info("yayın monitörü", "index", mon.Index, "name", mon.Name, "x", mon.X, "y", mon.Y,
		"width", mon.Width, "height", mon.Height, "monitors", fmt.Sprintf("%+v", ms))
	if h.d.Diagnose == nil {
		return
	}
	for _, l := range h.d.Diagnose() {
		h.d.Log.Info("ekran teşhisi", "line", l)
	}
}

func invalid(msg string) *protocol.Error {
	return &protocol.Error{Code: protocol.CodeInvalidParams, Message: msg}
}

// Handle, kontrol borusu işleyicisidir (ipc.Handler).
func (h *Helper) Handle(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
	switch method {
	case "screen.input":
		if e, ok := input.Parse(params); ok {
			h.onInput(func() { h.applyInput(e) })
		}
		return nil, nil
	case "screen.monitors":
		ms, err := h.refreshMonitors()
		if err != nil {
			return nil, &protocol.Error{Code: protocol.CodeUnavailable, Message: "Monitörler okunamadı"}
		}
		return map[string]any{"monitors": ms}, nil
	case "screen.configure":
		return h.configure(params)
	case "screen.cursor":
		var p struct {
			Active *bool `json:"active"`
		}
		if err := json.Unmarshal(params, &p); err != nil || p.Active == nil {
			return nil, invalid("active gerekli")
		}
		h.mu.Lock()
		h.cursorOn, h.lastCursor = *p.Active, nil
		h.mu.Unlock()
		return struct{}{}, nil
	case "screen.setApproved":
		var p struct {
			Approved *bool `json:"approved"`
		}
		if err := json.Unmarshal(params, &p); err != nil || p.Approved == nil {
			return nil, invalid("approved gerekli")
		}
		h.setApproved(*p.Approved)
		return struct{}{}, nil
	}
	return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "Bilinmeyen metot"}
}

func (h *Helper) refreshMonitors() ([]Monitor, error) {
	ms, err := h.d.Monitors()
	if err != nil {
		h.d.Log.Warn("monitörler okunamadı", "err", err)
		return nil, err
	}
	if ms == nil {
		ms = []Monitor{}
	}
	h.mu.Lock()
	h.monitors = ms
	h.mu.Unlock()
	return ms, nil
}

func (h *Helper) configure(params json.RawMessage) (any, *protocol.Error) {
	var p struct {
		Monitor *int   `json:"monitor"`
		Quality string `json:"quality"`
	}
	if err := json.Unmarshal(params, &p); err != nil || p.Monitor == nil {
		return nil, invalid("monitor ve quality gerekli")
	}
	q, ok := capture.ParseQuality(p.Quality)
	if !ok {
		return nil, invalid("quality low, medium veya high olmalı")
	}
	ms, err := h.refreshMonitors()
	if err != nil {
		return nil, &protocol.Error{Code: protocol.CodeUnavailable, Message: "Monitörler okunamadı"}
	}
	var mon *Monitor
	for i := range ms {
		if ms[i].Index == *p.Monitor {
			mon = &ms[i]
		}
	}
	if mon == nil {
		return nil, invalid("monitör yok")
	}
	h.logDisplay(*mon, ms)
	h.mu.Lock()
	h.stopCaptureLocked()
	h.cfg = &config{monitor: *mon, quality: q}
	h.ensureCaptureLocked()
	run := h.run
	h.mu.Unlock()

	enc := ""
	if run != nil {
		select {
		case enc = <-run.started:
			select { // sonraki okuyucular için geri koy (yakalama araya girdiyse gerek yok)
			case run.started <- enc:
			default:
			}
		case <-run.done:
		case <-time.After(StartWait):
		}
	}
	if enc == noEncoderMark {
		return ConfigureResult{Width: mon.Width, Height: mon.Height, NoEncoder: true}, nil
	}
	return ConfigureResult{Encoder: enc, Width: mon.Width, Height: mon.Height}, nil
}

// noEncoderMark: started kanalında "hiçbir kodlayıcı açılamadı".
const noEncoderMark = "\x00none"

// ConfigureResult, `screen.configure` yanıtıdır. Encoder boşsa yakalama henüz başlamadı (güvenli
// masaüstü onaysız, ekran kapalı) — hata değildir; NoEncoder hiçbir kodlayıcının açılmadığını bildirir.
type ConfigureResult struct {
	Encoder   string `json:"encoder"`
	Width     int    `json:"width"`
	Height    int    `json:"height"`
	NoEncoder bool   `json:"noEncoder,omitempty"`
}

func (h *Helper) setApproved(v bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.approved = v
	if v {
		h.ensureCaptureLocked()
		return
	}
	if h.secure {
		h.stopCaptureLocked()
		h.secureNotified = false // yetki yayın sürerken bitti: kumandaya yeniden bildirilir
		h.ensureCaptureLocked()
	}
}
