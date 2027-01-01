package support

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"slices"
	"sync"
	"sync/atomic"
	"time"
)

var (
	ErrBusy            = errors.New("support: başka bir görüşme sürüyor")
	ErrNoSession       = errors.New("support: kullanıcı oturumu yok")
	ErrNoCall          = errors.New("support: görüşme yok")
	ErrBadSDP          = errors.New("support: SDP geçersiz")
	ErrMediaNotAllowed = errors.New("support: kabul edilmeyen ortam")
)

// CooldownError: az önce kabul edilmeyen kumanda yeniden sormadan beklemelidir.
type CooldownError struct{ RetryAfter time.Duration }

func (e *CooldownError) Error() string { return "support: yeni istek için beklenmeli" }

// Görüşmenin bitiş nedenleri (`support.ended`).
const (
	ReasonRejected        = "rejected"         // bilgisayarda reddedildi
	ReasonTimeout         = "timeout"          // 60 saniyede yanıt verilmedi
	ReasonLocked          = "locked"           // ekran kilitli ya da kilitlendi
	ReasonUserEnded       = "user_ended"       // bilgisayardaki kişi bitirdi
	ReasonAdminEnded      = "admin_ended"      // yönetici bitirdi
	ReasonIndicatorFailed = "indicator_failed" // gösterge ya da soru açılamadı
	ReasonIndicatorLost   = "indicator_lost"   // gösterge kapandı
	ReasonNoApp           = "no_app"           // masaüstü uygulaması açılmadı
	ReasonAppClosed       = "app_closed"       // masaüstü uygulaması kapandı
	ReasonMediaFailed     = "media_failed"     // mikrofon açılamadı
	ReasonConnectFailed   = "connect_failed"   // iki uygulama birbirine bağlanamadı
	ReasonConnection      = "connection"       // yöneticinin bağlantısı koptu
	ReasonAdminRequired   = "admin_required"   // sıkı modda Yönetici Modu bitti
	ReasonStopped         = "stopped"          // servis duruyor
)

// Görüşmenin durumları (`support.state`).
const (
	StateAsking     = "asking"
	StateOpening    = "opening" // kabul edildi; gösterge ve uygulama açılıyor
	StateConnecting = "connecting"
	StateActive     = "active"
)

// Countdown, sormadan başlayan görüşmede göstergenin ortamlardan önce göründüğü saniyedir.
const Countdown = 5

// Caller oturum yardımcısıdır.
type Caller interface {
	Call(ctx context.Context, method string, params any) (json.RawMessage, error)
}

// Party görüşmenin bir ucudur: kumandanın bağlantısı ya da masaüstü uygulamasınınki.
type Party interface {
	Name() string
	SendEvent(name string, data any)
}

// Options, yöneticinin bağımlılıklarıdır.
type Options struct {
	// Helper konsol oturumunun yardımcısıdır; oturum yoksa nil döner.
	Helper func() Caller
	// Prompt, kabul sorusu açıkken uzaktan girişi keser; dönen işlev yeniden açar.
	Prompt func() (release func())
	// Watched, görüşme sürerken ekran yayınının göstergesini gizlenemez yapar (nil olabilir).
	Watched func(on bool)
	// Record denetim günlüğüne yazar.
	Record func(p Party, action, result, detail string)
	Log    *slog.Logger

	// Süreler; 0 → varsayılan.
	AskTimeout, JoinTimeout, ConnectTimeout, LeaveTimeout, Cooldown time.Duration
	// Second, sormadan başlayan görüşmenin geri sayımındaki bir saniyedir.
	Second time.Duration
}

// Manager aynı anda tek görüşmeyi yönetir.
type Manager struct {
	o         Options
	prompting atomic.Int32

	mu     sync.Mutex
	cur    *call
	denied map[string]time.Time // kumandanın kimliği → yeniden sorabileceği an
}

type call struct {
	id, ticket, client string
	owner              Party
	h                  Caller
	ctx                context.Context
	end                context.CancelCauseFunc
	direct             bool       // sorulmadan başlar (ADR-0116)
	strip              sync.Mutex // gösterge çağrıları sırayla gider; kapatma en sondadır

	// Manager.mu altında:
	state     string
	media     []Medium
	adding    bool     // ortam ekleme sorusu sürüyor
	starts    int      // geri sayımda kalan saniye; 0: başladı
	coming    []Medium // kabul edildi, göstergeye yazılıyor; henüz açılamaz
	peer      Party
	offered   bool
	ended     bool
	joined    chan struct{}
	connected chan struct{}
	left      chan struct{}
}

type endReason string

func (r endReason) Error() string { return string(r) }

// New yöneticiyi kurar.
func New(o Options) *Manager {
	def := func(d *time.Duration, v time.Duration) {
		if *d <= 0 {
			*d = v
		}
	}
	def(&o.AskTimeout, 60*time.Second)
	def(&o.JoinTimeout, 30*time.Second)
	def(&o.ConnectTimeout, 25*time.Second)
	def(&o.LeaveTimeout, 5*time.Second)
	def(&o.Cooldown, 30*time.Second)
	def(&o.Second, time.Second)
	if o.Prompt == nil {
		o.Prompt = func() func() { return func() {} }
	}
	if o.Watched == nil {
		o.Watched = func(bool) {}
	}
	if o.Record == nil {
		o.Record = func(Party, string, string, string) {}
	}
	if o.Log == nil {
		o.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	return &Manager{o: o, denied: map[string]time.Time{}}
}

// Active, görüşme isteğinin ya da görüşmenin sürdüğüdür.
func (m *Manager) Active() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.cur != nil
}

// Prompting: kabul sorusu açık; uzaktan giriş iletilmemeli.
func (m *Manager) Prompting() bool { return m.prompting.Load() > 0 }

// Request yeni görüşme ister; soru arka planda sorulur, sonucu olayla bildirilir. direct: sorulmaz,
// gösterge açılır ve geri sayımdan sonra başlar.
func (m *Manager) Request(owner Party, client string, media []Medium, direct bool) (id string, err error) {
	h := m.o.Helper()
	if h == nil {
		return "", ErrNoSession
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.cur != nil {
		return "", ErrBusy
	}
	if left := time.Until(m.denied[client]); left > 0 {
		return "", &CooldownError{left}
	}
	delete(m.denied, client)
	ctx, end := context.WithCancelCause(context.Background())
	c := &call{id: rand.Text(), ticket: rand.Text(), client: client, owner: owner, h: h, ctx: ctx, end: end, direct: direct,
		state: StateAsking, media: slices.Clone(media),
		joined: make(chan struct{}), connected: make(chan struct{}), left: make(chan struct{})}
	if direct {
		c.starts = Countdown
	}
	m.cur = c
	go m.run(c)
	return c.id, nil
}

func (m *Manager) run(c *call) {
	reason, shown := m.flow(c)
	m.finish(c, reason, shown)
}

// flow görüşmenin sırasıdır: soru, gösterge (sorulmadıysa geri sayımla), uygulama, bağlantı.
// Mikrofon ancak uygulama biletle katılınca açılır; bilet de ancak gösterge açıldıktan sonra verilir.
func (m *Manager) flow(c *call) (reason string, shown bool) {
	action := "support.accept"
	if c.direct {
		if r := m.ready(c); r != "" {
			return r, false
		}
		action = "support.direct"
	} else {
		granted, r := m.ask(c, m.open(c))
		if r != "" {
			return r, false
		}
		m.mu.Lock()
		c.media = granted
		m.mu.Unlock()
	}
	m.o.Watched(true)
	m.o.Record(c.owner, action, "allowed", mediaText(m.open(c)))
	m.setState(c, StateOpening)
	if err := m.indicate(c.ctx, c, true); err != nil {
		if r := causeOf(c); r != "" {
			return r, true
		}
		m.o.Log.Error("görüşme göstergesi açılamadı", "err", err)
		return ReasonIndicatorFailed, true
	}
	go m.watch(c)
	if c.direct {
		m.notice(c, "starting")
	} else {
		m.notice(c, "started")
	}
	if r := m.countdown(c); r != "" {
		return r, true
	}
	octx, cancel := context.WithTimeout(c.ctx, m.o.JoinTimeout)
	defer cancel()
	if _, err := c.h.Call(octx, "support.open", map[string]string{"ticket": c.ticket}); err != nil && c.ctx.Err() == nil {
		m.o.Log.Error("masaüstü uygulaması görüşme için açılamadı", "err", err)
		return ReasonNoApp, true
	}
	if r := wait(c, c.joined, m.o.JoinTimeout, ReasonNoApp); r != "" {
		return r, true
	}
	m.setState(c, StateConnecting)
	if r := wait(c, c.connected, m.o.ConnectTimeout, ReasonConnectFailed); r != "" {
		return r, true
	}
	m.setState(c, StateActive)
	m.o.Log.Info("görüşme başladı", "by", c.owner.Name(), "media", m.open(c))
	<-c.ctx.Done()
	return causeOf(c), true
}

// ready: ekran kilitliyken sormadan görüşme başlamaz.
func (m *Manager) ready(c *call) string {
	ctx, cancel := context.WithTimeout(c.ctx, 5*time.Second)
	defer cancel()
	raw, err := c.h.Call(ctx, "support.ready", nil)
	var res struct {
		Locked *bool `json:"locked"`
	}
	if err == nil {
		err = json.Unmarshal(raw, &res)
	}
	switch r := causeOf(c); {
	case r != "":
		return r
	case err != nil || res.Locked == nil:
		m.o.Log.Error("oturumun durumu okunamadı", "err", err)
		return ReasonIndicatorFailed
	case *res.Locked:
		return ReasonLocked
	}
	return ""
}

// countdown göstergeyi her saniye yenileyerek sayar; sorulmuşsa beklemez. Bu sürede bitirilen ya da
// göstergesi kaybolan görüşmede hiçbir ortam açılmaz.
func (m *Manager) countdown(c *call) string {
	for {
		m.mu.Lock()
		left := c.starts
		m.mu.Unlock()
		if left == 0 {
			return causeOf(c)
		}
		if r := wait(c, nil, m.o.Second, "tick"); r != "tick" {
			return r
		}
		m.mu.Lock()
		c.starts--
		m.mu.Unlock()
		if err := m.indicate(c.ctx, c, true); err != nil {
			if r := causeOf(c); r != "" {
				return r
			}
			return ReasonIndicatorLost
		}
	}
}

// open, o an açık olan ortamlardır.
func (m *Manager) open(c *call) []Medium {
	m.mu.Lock()
	defer m.mu.Unlock()
	return slices.Clone(c.media)
}

// causeOf bitirilmişse nedenini verir.
func causeOf(c *call) string {
	var r endReason
	if errors.As(context.Cause(c.ctx), &r) {
		return string(r)
	}
	return ""
}

func wait(c *call, ch <-chan struct{}, limit time.Duration, late string) string {
	t := time.NewTimer(limit)
	defer t.Stop()
	select {
	case <-ch:
		return causeOf(c)
	case <-c.ctx.Done():
		return causeOf(c)
	case <-t.C:
		return late
	}
}

// ask bilgisayarda kabul sorar ve kabul edilenleri verir; r boş değilse kabul edilmedi. Soru gerçekten kapanana dek uzaktan giriş kesiktir: yönetici
// kendi isteğini kendisi kabul edemesin.
func (m *Manager) ask(c *call, wanted []Medium) (granted []Medium, r string) {
	m.prompting.Add(1)
	release := m.o.Prompt()
	defer func() { release(); m.prompting.Add(-1) }()
	m.o.Log.Info("görüşme isteği soruluyor", "by", c.owner.Name(), "media", wanted)

	type answer struct {
		Approved bool     `json:"approved"`
		Reason   string   `json:"reason"`
		Media    []Medium `json:"media"`
	}
	var ans answer
	done := make(chan error, 1)
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), m.o.AskTimeout+3*time.Second)
		defer cancel()
		raw, err := c.h.Call(ctx, "support.confirm", map[string]any{
			"name": c.owner.Name(), "media": wanted, "timeoutMs": m.o.AskTimeout.Milliseconds()})
		if err == nil {
			err = json.Unmarshal(raw, &ans)
		}
		done <- err
	}()
	var err error
	select {
	case err = <-done:
	case <-c.ctx.Done():
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		_, _ = c.h.Call(ctx, "support.dismiss", nil)
		cancel()
		<-done
	}
	if r := causeOf(c); r != "" {
		return nil, r
	}
	switch {
	case err != nil:
		m.o.Log.Error("görüşme sorusu gösterilemedi", "err", err)
		return nil, ReasonIndicatorFailed
	case ans.Approved:
		// Yalnız istenenler kabul edilmiş sayılır.
		if granted = both(wanted, ans.Media); len(granted) > 0 {
			return granted, ""
		}
	case ans.Reason == ReasonTimeout, ans.Reason == ReasonLocked:
		return nil, ans.Reason
	}
	return nil, ReasonRejected
}

// Add süren görüşmeye ortam eklemek ister; bilgisayarda yeniden sorulur, direct ise geri sayımdan
// sonra eklenir. Ret görüşmeyi bitirmez.
// Sonuç `support.media` (added) ya da `support.addDeclined` olayıyla bildirilir.
func (m *Manager) Add(p Party, id string, media []Medium, direct bool) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	c, err := m.of(p, id)
	if err != nil {
		return err
	}
	if p != c.owner || c.state != StateActive || c.ctx.Err() != nil {
		return ErrNoCall
	}
	if c.adding {
		return ErrBusy
	}
	if len(both(c.media, media)) > 0 {
		return ErrBadMedia // zaten açık
	}
	if left := time.Until(m.denied[c.client]); left > 0 {
		return &CooldownError{left}
	}
	c.adding = true
	go m.add(c, slices.Clone(media), direct)
	return nil
}

// add ekleme sorusunu sorar. Sıra görüşmenin başındakiyle aynıdır: kabul, gösterge, ortam.
func (m *Manager) add(c *call, wanted []Medium, direct bool) {
	granted, r, action := wanted, "", "support.addDirect"
	if !direct {
		granted, r = m.ask(c, wanted)
		action = "support.accept"
	}
	if r != "" {
		m.mu.Lock()
		c.adding = false
		if r == ReasonRejected || r == ReasonTimeout {
			m.denied[c.client] = time.Now().Add(m.o.Cooldown)
		}
		m.mu.Unlock()
		if c.ctx.Err() != nil {
			return // görüşme bitti; onun nedeni bildirilir
		}
		result := "denied"
		if r == ReasonIndicatorFailed {
			result = "failed"
		}
		m.o.Record(c.owner, "support.add", result, r)
		c.owner.SendEvent("support.addDeclined", map[string]any{"callId": c.id, "media": wanted, "reason": r})
		return
	}
	m.o.Record(c.owner, action, "allowed", mediaText(granted))
	m.mu.Lock()
	c.coming = granted
	if direct {
		c.starts = Countdown
	}
	m.mu.Unlock()
	if err := m.indicate(c.ctx, c, true); err != nil {
		m.o.Log.Error("görüşme göstergesi güncellenemedi", "err", err)
		c.end(endReason(ReasonIndicatorLost))
		return
	}
	if direct {
		m.notice(c, "adding")
		if r := m.countdown(c); r != "" {
			c.end(endReason(r)) // zaten bittiyse etkisiz
			return
		}
	}
	m.mu.Lock()
	c.adding, c.coming = false, nil
	if c.ended || c.ctx.Err() != nil {
		m.mu.Unlock()
		return
	}
	c.media = union(c.media, granted)
	data := map[string]any{"callId": c.id, "media": slices.Clone(c.media), "added": granted}
	peer := c.peer
	m.mu.Unlock()
	c.owner.SendEvent("support.media", data) // teklif gelmeden bilsin
	peer.SendEvent("support.media", data)
}

// both iki listede de olan ortamlardır.
func both(a, b []Medium) []Medium {
	return slices.DeleteFunc(slices.Clone(a), func(md Medium) bool { return !slices.Contains(b, md) })
}

// union iki listenin birleşimidir, sabit sırada.
func union(a, b []Medium) []Medium {
	return slices.DeleteFunc(slices.Clone(all), func(md Medium) bool { return !slices.Contains(a, md) && !slices.Contains(b, md) })
}

func (m *Manager) indicate(ctx context.Context, c *call, on bool) error {
	c.strip.Lock()
	defer c.strip.Unlock()
	m.mu.Lock()
	media, coming, ended, starts := union(c.media, c.coming), []Medium(nil), c.ended, c.starts
	if starts > 0 && len(c.coming) > 0 { // henüz açılmayan, açık diye yazılmasın
		media, coming = slices.Clone(c.media), c.coming
	}
	m.mu.Unlock()
	if on && ended {
		return nil // biten görüşmenin göstergesi yeniden açılmasın
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	_, err := c.h.Call(ctx, "support.indicator", map[string]any{"active": on, "name": c.owner.Name(), "media": media, "coming": coming, "seconds": starts})
	return err
}

// notice bildirimi gösterir; kind: starting, started, adding ya da ended.
func (m *Manager) notice(c *call, kind string) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if _, err := c.h.Call(ctx, "support.notify", map[string]any{"name": c.owner.Name(), "kind": kind}); err != nil {
		m.o.Log.Warn("görüşme bildirimi gösterilemedi", "err", err)
	}
}

// watch göstergenin açık kaldığını izler. Yardımcı yanıt vermezse gösterge kapanmış sayılır.
func (m *Manager) watch(c *call) {
	for c.ctx.Err() == nil {
		ctx, cancel := context.WithTimeout(c.ctx, 15*time.Second)
		raw, err := c.h.Call(ctx, "support.watch", nil)
		cancel()
		var res struct {
			Reason string `json:"reason"`
		}
		if err == nil {
			err = json.Unmarshal(raw, &res)
		}
		if err != nil {
			res.Reason = ReasonIndicatorLost
		}
		if res.Reason != "" {
			c.end(endReason(res.Reason))
			return
		}
	}
}

// finish görüşmeyi kapatır. Gösterge, masaüstü uygulaması mikrofonu bıraktığını bildirene ya da
// bağlantısı kopana dek açık kalır; yanıt vermeyen uygulama kapatılır.
func (m *Manager) finish(c *call, reason string, shown bool) {
	c.end(endReason(reason))
	m.mu.Lock()
	c.ended = true
	peer := c.peer
	switch reason {
	case ReasonRejected, ReasonTimeout, ReasonUserEnded: // bitiren kişi hemen yeniden aranmasın
		m.denied[c.client] = time.Now().Add(m.o.Cooldown)
	}
	m.mu.Unlock()
	data := map[string]string{"callId": c.id, "reason": reason}
	if peer != nil {
		peer.SendEvent("support.ended", data)
	}
	c.owner.SendEvent("support.ended", data)
	if peer != nil && !leftIn(c, m.o.LeaveTimeout) {
		m.o.Log.Error("masaüstü uygulaması görüşmeyi kapatmadı; uygulama kapatılıyor")
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		if _, err := c.h.Call(ctx, "support.kill", nil); err != nil {
			m.o.Log.Error("masaüstü uygulaması kapatılamadı", "err", err)
		}
		cancel()
		<-c.left // süreç bitince bağlantısı kopar; o zamana dek gösterge açık kalır
	}
	if shown {
		if err := m.indicate(context.Background(), c, false); err != nil {
			m.o.Log.Warn("görüşme göstergesi kapatılamadı", "err", err)
		}
		m.o.Watched(false)
		m.notice(c, "ended")
	}
	result := "allowed"
	switch reason {
	case ReasonRejected, ReasonTimeout, ReasonLocked:
		if !shown {
			result = "denied"
		}
	case ReasonUserEnded, ReasonAdminEnded:
	default:
		result = "failed"
	}
	m.o.Record(c.owner, "support.end", result, reason)
	m.o.Log.Info("görüşme bitti", "by", c.owner.Name(), "reason", reason)
	m.mu.Lock()
	m.cur = nil
	m.mu.Unlock()
}

func leftIn(c *call, d time.Duration) bool {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-c.left:
		return true
	case <-t.C:
		return false
	}
}

func (m *Manager) setState(c *call, s string) {
	m.mu.Lock()
	c.state = s
	data := map[string]any{"callId": c.id, "state": s, "media": slices.Clone(c.media)}
	if c.starts > 0 {
		data["seconds"] = c.starts
	}
	peer, ended := c.peer, c.ctx.Err() != nil
	m.mu.Unlock()
	if ended {
		return
	}
	c.owner.SendEvent("support.state", data)
	if peer != nil {
		peer.SendEvent("support.state", data)
	}
}

// of, p'nin tarafı olduğu süren görüşmeyi verir; m.mu altında çağrılır.
func (m *Manager) of(p Party, id string) (*call, error) {
	c := m.cur
	if c == nil || c.id != id || c.ended || p == nil || p != c.owner && p != c.peer {
		return nil, ErrNoCall
	}
	return c, nil
}

// Joined, biletle katılan masaüstü uygulamasına verilen bilgidir.
type Joined struct {
	CallID string   `json:"callId"`
	Name   string   `json:"name"`
	Media  []Medium `json:"media"`
}

// Join masaüstü uygulamasını görüşmeye bağlar. Bilet tek kullanımlıktır ve gösterge açıldıktan
// sonra yalnız konsol oturumundaki uygulamaya verilir.
func (m *Manager) Join(p Party, ticket string) (Joined, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	c := m.cur
	if c == nil || c.ended || c.state != StateOpening || c.peer != nil || c.ctx.Err() != nil ||
		subtle.ConstantTimeCompare([]byte(ticket), []byte(c.ticket)) != 1 {
		return Joined{}, ErrNoCall
	}
	c.peer = p
	close(c.joined)
	return Joined{CallID: c.id, Name: c.owner.Name(), Media: slices.Clone(c.media)}, nil
}

// Offer masaüstü uygulamasının teklifini kumandaya iletir.
func (m *Manager) Offer(p Party, id, sdp string) error {
	m.mu.Lock()
	c, err := m.of(p, id)
	if err == nil && p != c.peer {
		err = ErrNoCall
	}
	if err == nil {
		if err = checkSDP(sdp, true, c.media); err == nil {
			c.offered = true
		}
	}
	m.mu.Unlock()
	if err != nil {
		return err
	}
	c.owner.SendEvent("support.offer", map[string]string{"callId": id, "sdp": sdp})
	return nil
}

// Answer kumandanın cevabını masaüstü uygulamasına iletir.
func (m *Manager) Answer(p Party, id, sdp string) error {
	m.mu.Lock()
	c, err := m.of(p, id)
	if err == nil && (p != c.owner || !c.offered) {
		err = ErrNoCall
	}
	var peer Party
	if err == nil {
		if err = checkSDP(sdp, false, c.media); err == nil {
			c.offered = false
			peer = c.peer
		}
	}
	m.mu.Unlock()
	if err != nil {
		return err
	}
	peer.SendEvent("support.answer", map[string]string{"callId": id, "sdp": sdp})
	return nil
}

// Connected: masaüstü uygulaması karşıya bağlandı.
func (m *Manager) Connected(p Party, id string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	c, err := m.of(p, id)
	if err != nil {
		return err
	}
	if p != c.peer {
		return ErrNoCall
	}
	select {
	case <-c.connected:
	default:
		close(c.connected)
	}
	return nil
}

// Close bir ortamı kapatır; iki taraf da kapatabilir. Son ortam kapanınca görüşme biter.
// failed: ortam açılamadığı için kapandı; karşı tarafa nedeniyle bildirilir.
func (m *Manager) Close(p Party, id string, md Medium, failed bool) error {
	m.mu.Lock()
	c, err := m.of(p, id)
	if err != nil {
		m.mu.Unlock()
		return err
	}
	i := slices.Index(c.media, md)
	if i < 0 {
		m.mu.Unlock()
		return nil // zaten kapalı
	}
	if len(c.media) == 1 {
		m.mu.Unlock()
		if failed {
			c.end(endReason(ReasonMediaFailed))
			return nil
		}
		return m.End(p, id, "")
	}
	c.media = slices.Delete(slices.Clone(c.media), i, i+1)
	data := map[string]any{"callId": id, "media": slices.Clone(c.media)}
	result := "allowed"
	if failed {
		data["failed"], result = md, "failed"
	}
	owner, peer, asking := c.owner, c.peer, c.state == StateAsking
	m.mu.Unlock()
	if peer != nil {
		peer.SendEvent("support.media", data) // önce ortam kapansın, sonra gösterge değişsin
	}
	owner.SendEvent("support.media", data)
	m.o.Record(owner, "support.close", result, string(md))
	if !asking {
		if err := m.indicate(c.ctx, c, true); err != nil {
			c.end(endReason(ReasonIndicatorLost))
		}
	}
	return nil
}

// End görüşmeyi bitirir. reason yalnız masaüstü uygulamasının bildirdiği hatadır; boşsa bitiren
// taraftan çıkarılır.
func (m *Manager) End(p Party, id, reason string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	c, err := m.of(p, id)
	if err != nil {
		return err
	}
	switch {
	case p == c.owner:
		reason = ReasonAdminEnded
	case reason != ReasonMediaFailed && reason != ReasonConnectFailed:
		reason = ReasonUserEnded
	}
	c.end(endReason(reason))
	return nil
}

// Left: masaüstü uygulaması mikrofonu kapattı ve görüşmeden çıktı.
func (m *Manager) Left(p Party, id string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if c := m.cur; c != nil && c.id == id && c.peer != nil && c.peer == p {
		c.leave()
	}
}

// leave, Manager.mu altında çağrılır.
func (c *call) leave() {
	select {
	case <-c.left:
	default:
		close(c.left)
	}
	c.end(endReason(ReasonAppClosed)) // zaten bitmişse etkisiz
}

// ConnClosed kopan bağlantının görüşmesini bitirir.
func (m *Manager) ConnClosed(p Party) { m.Revoke(p, ReasonConnection) }

// Revoke p'nin tarafı olduğu görüşmeyi reason ile bitirir.
func (m *Manager) Revoke(p Party, reason string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	c := m.cur
	if c == nil || p == nil {
		return
	}
	switch p {
	case c.owner:
		c.end(endReason(reason))
	case c.peer:
		c.leave()
	}
}

// Stop süren görüşmeyi bitirir ve kapanmasını kısa süre bekler (servis duruyor).
func (m *Manager) Stop() {
	m.mu.Lock()
	c := m.cur
	m.mu.Unlock()
	if c == nil {
		return
	}
	c.end(endReason(ReasonStopped))
	for deadline := time.Now().Add(3 * time.Second); m.Active() && time.Now().Before(deadline); {
		time.Sleep(20 * time.Millisecond)
	}
}

func mediaText(media []Medium) string {
	s := ""
	for i, md := range media {
		if i > 0 {
			s += ","
		}
		s += string(md)
	}
	return s
}
