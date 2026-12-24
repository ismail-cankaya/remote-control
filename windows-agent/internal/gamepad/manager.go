package gamepad

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"strconv"
	"sync"
	"time"

	"github.com/pion/webrtc/v4"
)

// MaxPads, aynı anda açık kol sınırıdır (XInput dört kol görür).
const MaxPads = 4

var (
	// ErrLimit: dört kol da dolu.
	ErrLimit = errors.New("gamepad: bütün kollar dolu")
	// ErrNotActive: bu bağlantının böyle bir kolu yok.
	ErrNotActive = errors.New("gamepad: kol yok")
)

// Owner, kolu açan kumanda bağlantısıdır.
type Owner interface {
	Name() string
	ClientID() string
	SendEvent(name string, data any)
}

// Deps, yöneticinin bağımlılıklarıdır. Sıfır süreler varsayılan alır.
type Deps struct {
	Backends      []Backend // tercih sırasıyla
	Log           *slog.Logger
	Blocked       func() bool   // bilgisayarda onay sorusu açık; kol boşta görünür (nil olabilir)
	Silence       time.Duration // bu kadar veri gelmezse düğmeler bırakılır (500 ms)
	AnswerTimeout time.Duration // teklif sonrası bağlanma sınırı (15 sn)
	RumbleRepeat  time.Duration // süren titreşimin yinelenmesi (150 ms)
}

// Status, gamepad.status sonucudur.
type Status struct {
	Driver  string  `json:"driver"`  // ready | missing | error
	Backend *string `json:"backend"` // viiper | vigem
	Problem *string `json:"problem"` // exposed | no_session | failed
	InUse   int     `json:"inUse"`
	Max     int     `json:"max"`
}

// StartResult, gamepad.start sonucudur.
type StartResult struct {
	GamepadID string `json:"gamepadId"`
	Player    *int   `json:"player"`
	SDP       string `json:"sdp"`
}

// Manager açık kolları yönetir: her kumandaya en çok bir, toplam en çok MaxPads.
type Manager struct {
	d Deps

	mu     sync.Mutex
	nextID int
	pads   map[string]*active // clientID → kol; açılmakta olan da yer tutar
	closed bool
}

type active struct {
	m      *Manager
	id     string
	owner  Owner
	ctx    context.Context
	cancel context.CancelFunc
	// box, sürücüye verilecek en yeni durumdur (tek yer).
	box chan Report
	// done, kol sürücüden çıkıp yeri boşalınca kapanır.
	done chan struct{}

	mu        sync.Mutex
	pad       Pad
	peer      *peer
	connected bool
	stopped   bool
	hasSeq    bool
	lastSeq   uint32
}

// NewManager oluşturur.
func NewManager(d Deps) *Manager {
	if d.Log == nil {
		d.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	if d.Silence <= 0 {
		d.Silence = 500 * time.Millisecond
	}
	if d.AnswerTimeout <= 0 {
		d.AnswerTimeout = 15 * time.Second
	}
	if d.RumbleRepeat <= 0 {
		d.RumbleRepeat = 150 * time.Millisecond
	}
	return &Manager{d: d, pads: map[string]*active{}}
}

// ready, tercih sırasındaki ilk hazır arka ucu döner; yoksa en anlamlı hatayı.
func (m *Manager) ready(ctx context.Context) (Backend, error) {
	res := ErrDriverMissing
	for _, b := range m.d.Backends {
		err := b.Probe(ctx)
		if err == nil {
			return b, nil
		}
		if !errors.Is(err, ErrDriverMissing) {
			m.d.Log.Warn("kol sürücüsü kullanılamıyor", "backend", b.Name(), "err", err)
			if errors.Is(res, ErrDriverMissing) {
				res = err
			}
		}
	}
	return nil, res
}

// open tercih sırasıyla kol açmayı dener: hazır görünen sürücü kolu takamazsa (ör. VIIPER var
// ama usbip-win2 kurulu değil) sıradakine geçilir.
func (m *Manager) open(ctx context.Context) (Pad, string, error) {
	res := ErrDriverMissing
	for _, b := range m.d.Backends {
		err := b.Probe(ctx)
		if err == nil {
			var pad Pad
			if pad, err = b.Open(ctx); err == nil {
				return pad, b.Name(), nil
			}
		}
		if ctx.Err() != nil {
			return nil, "", err
		}
		if !errors.Is(err, ErrDriverMissing) {
			m.d.Log.Warn("oyun kolu açılamadı", "backend", b.Name(), "err", err)
			if errors.Is(res, ErrDriverMissing) {
				res = err
			}
		}
	}
	return nil, "", res
}

// Status sürücünün durumunu ve başka kumandaların açık kol sayısını döner (soranın kendi eski
// kolu Start'ta zaten değişir).
func (m *Manager) Status(ctx context.Context, clientID string) Status {
	b, err := m.ready(ctx)
	m.mu.Lock()
	st := Status{InUse: len(m.pads), Max: MaxPads}
	if m.pads[clientID] != nil {
		st.InUse--
	}
	m.mu.Unlock()
	str := func(s string) *string { return &s }
	switch {
	case err == nil:
		st.Driver, st.Backend = "ready", str(b.Name())
	case errors.Is(err, ErrDriverMissing):
		st.Driver = "missing"
	case errors.Is(err, ErrNoSession):
		st.Driver, st.Problem = "error", str("no_session")
	case errors.Is(err, ErrExposed):
		st.Driver, st.Problem = "error", str("exposed")
	default:
		st.Driver, st.Problem = "error", str("failed")
	}
	return st
}

// Start kolu PC'ye takar ve WebRTC teklifini döner. Kumandanın önceki kolu (ör. yarı açık
// kalmış eski bağlantıdan) önce kapanır.
func (m *Manager) Start(ctx context.Context, owner Owner) (StartResult, error) {
	pctx, cancel := context.WithCancel(context.Background())
	a := &active{m: m, owner: owner, ctx: pctx, cancel: cancel, box: make(chan Report, 1), done: make(chan struct{})}
	m.mu.Lock()
	for old := m.pads[owner.ClientID()]; old != nil; old = m.pads[owner.ClientID()] {
		m.mu.Unlock()
		old.stop("replaced")
		// Kapanmakta olabilir; yerini sürücü kolu bırakınca verir.
		select {
		case <-old.done:
		case <-ctx.Done():
			cancel()
			return StartResult{}, ctx.Err()
		}
		m.mu.Lock()
	}
	if m.closed || len(m.pads) >= MaxPads {
		m.mu.Unlock()
		cancel()
		return StartResult{}, ErrLimit
	}
	m.nextID++
	a.id = strconv.Itoa(m.nextID)
	m.pads[owner.ClientID()] = a
	m.mu.Unlock()

	fail := func(err error) (StartResult, error) {
		a.stop("")
		return StartResult{}, err
	}
	// Açılırken bağlantı koparsa ya da eşleştirme iptal edilirse beklenmez.
	octx, ocancel := context.WithCancel(ctx)
	defer ocancel()
	defer context.AfterFunc(pctx, ocancel)()

	pad, backend, err := m.open(octx)
	if err != nil {
		return fail(err)
	}
	if !a.setPad(pad) {
		_ = pad.Close()
		return fail(ErrNotActive)
	}
	p, err := newPeer(a.onMessage, a.onState)
	if err != nil {
		return fail(err)
	}
	if !a.setPeer(p) {
		p.close()
		return fail(ErrNotActive)
	}
	sdp, err := p.offer()
	if err != nil {
		return fail(err)
	}
	if ctx.Err() != nil || pctx.Err() != nil {
		return fail(ErrNotActive)
	}
	go a.pump()
	go a.rumble()
	time.AfterFunc(m.d.AnswerTimeout, func() {
		a.mu.Lock()
		ok := a.connected
		a.mu.Unlock()
		if !ok {
			a.stop("ice")
		}
	})
	m.d.Log.Info("oyun kolu takıldı", "id", a.id, "backend", backend, "by", owner.Name())
	res := StartResult{GamepadID: a.id, SDP: sdp}
	if n := pad.Player(); n > 0 {
		res.Player = &n
	}
	return res, nil
}

func (m *Manager) owned(owner Owner, id string) (*active, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	a := m.pads[owner.ClientID()]
	if a == nil || a.owner != owner || a.id != id {
		return nil, ErrNotActive
	}
	return a, nil
}

// Answer kumandanın SDP cevabını uygular.
func (m *Manager) Answer(owner Owner, id, sdp string) error {
	a, err := m.owned(owner, id)
	if err != nil {
		return err
	}
	a.mu.Lock()
	p := a.peer
	a.mu.Unlock()
	if p == nil {
		return ErrNotActive
	}
	return p.answer(sdp)
}

// Stop kolu çıkarır.
func (m *Manager) Stop(owner Owner, id string) error {
	a, err := m.owned(owner, id)
	if err != nil {
		return err
	}
	a.stop("client")
	return nil
}

// ConnClosed, kumanda bağlantısı kapanınca onun kolunu çıkarır.
func (m *Manager) ConnClosed(owner Owner) {
	m.mu.Lock()
	a := m.pads[owner.ClientID()]
	m.mu.Unlock()
	if a != nil && a.owner == owner {
		a.stop("")
	}
}

// RevokeClient, eşleştirmesi iptal edilen ya da sıkı modda yetkisi biten kumandanın kolunu
// hemen çıkarır; reason boşsa kumandaya bildirilmez.
func (m *Manager) RevokeClient(clientID, reason string) {
	m.mu.Lock()
	a := m.pads[clientID]
	m.mu.Unlock()
	if a != nil {
		a.stop(reason)
	}
}

// StopAll, servis dururken bütün kolları çıkarır; yenisi açılmaz.
func (m *Manager) StopAll() {
	m.mu.Lock()
	m.closed = true
	all := make([]*active, 0, len(m.pads))
	for _, a := range m.pads {
		all = append(all, a)
	}
	m.mu.Unlock()
	for _, a := range all {
		a.stop("error")
	}
}

func (a *active) setPad(p Pad) bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.stopped {
		return false
	}
	a.pad = p
	return true
}

func (a *active) setPeer(p *peer) bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.stopped {
		return false
	}
	a.peer = p
	return true
}

// stop kolu çıkarır; tek sefer çalışır. reason boşsa kumandaya olay gitmez.
func (a *active) stop(reason string) {
	a.mu.Lock()
	if a.stopped {
		a.mu.Unlock()
		return
	}
	a.stopped = true
	pad, p := a.pad, a.peer
	a.mu.Unlock()
	a.cancel()
	// Kol, eşin kapanması beklenmeden çıkar; sürücü basılı düğmeleri de kaldırır.
	if pad != nil {
		if err := pad.Close(); err != nil {
			a.m.d.Log.Warn("oyun kolu çıkarılamadı", "id", a.id, "err", err)
		}
	}
	a.m.mu.Lock()
	if a.m.pads[a.owner.ClientID()] == a {
		delete(a.m.pads, a.owner.ClientID())
	}
	a.m.mu.Unlock()
	close(a.done)
	if p != nil {
		go p.close() // pion geri çağrısından da gelinebilir
		a.m.d.Log.Info("oyun kolu çıkarıldı", "id", a.id, "reason", reason)
	}
	if reason != "" {
		go a.owner.SendEvent("gamepad.stopped", map[string]string{"gamepadId": a.id, "reason": reason})
	}
}

func (a *active) onState(st webrtc.PeerConnectionState) {
	switch st {
	case webrtc.PeerConnectionStateConnected:
		a.mu.Lock()
		a.connected = true
		a.mu.Unlock()
	case webrtc.PeerConnectionStateFailed, webrtc.PeerConnectionStateClosed:
		a.stop("ice")
	}
}

// onMessage en yeni durumu kutuya bırakır; sürücü yavaşsa ağ okuması beklemez.
func (a *active) onMessage(b []byte) {
	seq, r, ok := parseReport(b)
	if !ok {
		return
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.stopped || (a.hasSeq && !newer(seq, a.lastSeq)) {
		return
	}
	a.hasSeq, a.lastSeq = true, seq
	select {
	case <-a.box:
	default:
	}
	a.box <- r // tek yazar (kilit altında) olduğundan yer vardır
}

// pump durumu sürücüye yazar; Silence boyunca yeni durum gelmezse düğmeleri bırakır.
func (a *active) pump() {
	t := time.NewTimer(a.m.d.Silence)
	defer t.Stop()
	last := Report{}
	write := func(r Report) bool {
		if a.m.d.Blocked != nil && a.m.d.Blocked() {
			r = Report{} // kolu fareye çeviren programla soru uzaktan onaylanamasın
		}
		if r == last {
			return true
		}
		if err := a.pad.Submit(r); err != nil {
			if a.ctx.Err() == nil {
				a.m.d.Log.Warn("oyun kolu sürücüsü yanıt vermedi", "id", a.id, "err", err)
				a.stop("driver")
			}
			return false
		}
		last = r
		return true
	}
	for {
		select {
		case <-a.ctx.Done():
			return
		case r := <-a.box:
			if !write(r) {
				return
			}
			t.Reset(a.m.d.Silence)
		case <-t.C:
			if !write(Report{}) {
				return
			}
		}
	}
}

// rumble titreşimi telefona iletir. Kanal kayıplı olduğundan süren titreşim yinelenir; durma
// da birkaç kez gönderilir.
func (a *active) rumble() {
	t := time.NewTicker(a.m.d.RumbleRepeat)
	defer t.Stop()
	var cur Rumble
	left := 0 // kalan yineleme (yalnız durmuşken sayılır)
	src := a.pad.Rumble()
	for {
		select {
		case <-a.ctx.Done():
			return
		case r, ok := <-src:
			if !ok {
				// Sürücü ya da VIIPER sunucusu kolu kendisi kapattı.
				a.stop("driver")
				return
			}
			cur, left = r, 3
			a.peer.send(encodeRumble(cur))
		case <-t.C:
			if cur == (Rumble{}) {
				if left == 0 {
					continue
				}
				left--
			}
			a.peer.send(encodeRumble(cur))
		}
	}
}
