package digitalbalance

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"os"
	"reflect"
	"slices"
	"sync"
	"time"
)

const (
	redialEvery = 5 * time.Second
	// callTimeout: uygulama adını oturum yardımcısı çözerken bekleyebilir.
	callTimeout   = 30 * time.Second
	importTimeout = 2 * time.Minute
)

// Options köprünün bağımlılıklarıdır.
type Options struct {
	Dial      func(ctx context.Context) (io.ReadWriteCloser, error)
	Installed func() bool
	// Host motora bildirilen durumdur.
	Host func() Host
	// Moved: eski veri taşındı. SetMoved bunu yazar. Export taşınacak veridir.
	Moved    func() (bool, error)
	SetMoved func() error
	Export   func() (any, error)
	// Old, veri taşınana dek hesapların sınırlarıdır.
	Old func() Accounts
	// Verify karartılan ekranda yazılan parolayı doğrular.
	Verify func(key, password string) *Error
	// Event sırayla çağrılır. Changed: süreler ya da kurallar değişti.
	Event   func(Event)
	Changed func()
	// StateChanged: motor geldi, gitti ya da sürümü değişti.
	StateChanged func()
	// File, motor çalışmazken de Yönetici Modu'nun koruması sürsün diye hesapların son hâlidir.
	File string
	Log  *slog.Logger
}

// Info motorun durumudur.
type Info struct {
	State string
	// Update: hangisi güncellenmeli, "engine" ya da "app" (StateUpdate).
	Update string
	Engine string // motorun sürümü
	Shares bool   // başka bilgisayarda geçen süreyi sınırdan düşebiliyor (motor 1.6)
}

// Bridge motora tek bağlantıyı açık tutar.
type Bridge struct {
	o    Options
	poke chan struct{}

	hostMu sync.Mutex // Host bildirimleri sırayla gider

	mu       sync.Mutex
	info     Info
	conn     *link
	accounts Accounts
}

// New kurar; Run'a kadar bağlanmaz.
func New(o Options) *Bridge {
	if o.Log == nil {
		o.Log = slog.New(slog.DiscardHandler)
	}
	b := &Bridge{o: o, poke: make(chan struct{}, 1), info: Info{State: StateAbsent}}
	if o.Installed() {
		b.info.State = StateStopped
	}
	if moved, err := o.Moved(); err == nil && !moved {
		b.accounts = o.Old()
	} else if raw, err := os.ReadFile(o.File); err == nil {
		if err := json.Unmarshal(raw, &b.accounts); err != nil {
			o.Log.Warn("hesapların son durumu okunamadı", "err", err)
		}
	}
	return b
}

// Info motorun şimdiki durumudur.
func (b *Bridge) Info() Info {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.info
}

// Accounts hesapların bilinen son durumudur; motor çalışmazken de yanıt verir.
func (b *Bridge) Accounts() []Account {
	b.mu.Lock()
	defer b.mu.Unlock()
	return slices.Clone(b.accounts.List)
}

func (b *Bridge) account(sid string) (a Account) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if i := slices.IndexFunc(b.accounts.List, func(x Account) bool { return x.SID == sid }); i >= 0 {
		a = b.accounts.List[i]
	}
	return a
}

// AnyLimits: bir hesapta sınır var.
func (b *Bridge) AnyLimits() bool { b.mu.Lock(); defer b.mu.Unlock(); return b.accounts.Any }

// Limited: hesabın süre sınırı ya da çocuk profili var.
func (b *Bridge) Limited(sid string) bool { return b.account(sid).Limited }

// Shared: hesap ortak kullanılıyor.
func (b *Bridge) Shared(sid string) bool { return b.account(sid).Shared }

// Handed: hesap "Birine ver" ile verilebiliyor (own) ve şu an başkasında (given).
func (b *Bridge) Handed(sid string) (own, given bool) {
	a := b.account(sid)
	return a.Shared && (a.Child == "on" || a.Child == "off"), a.Shared && a.Child == "on"
}

// Name hesabın son bilinen adıdır.
func (b *Bridge) Name(sid string) string { return b.account(sid).Name }

// AnyShared: ortak hesap var.
func (b *Bridge) AnyShared() bool {
	return slices.ContainsFunc(b.Accounts(), func(a Account) bool { return a.Shared })
}

// ShutdownLock: karartılmış ekranda kapatmak parola ister.
func (b *Bridge) ShutdownLock() bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.accounts.ShutdownLock
}

// Refresh parola ya da dil değişince çağrılır; durum motora arkada bildirilir.
func (b *Bridge) Refresh() {
	select {
	case b.poke <- struct{}{}:
	default:
	}
}

// Sync durumu motora hemen bildirir: ekranı açacak hesap, hesap ortak yapılmadan bilinmeli.
func (b *Bridge) Sync(ctx context.Context) error {
	c, err := b.ready()
	if err != nil {
		return err
	}
	return b.sendHost(ctx, c)
}

func (b *Bridge) ready() (*link, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.info.State == StateUpdate {
		return nil, ErrUpdate
	}
	if b.conn == nil {
		return nil, ErrNoEngine
	}
	return b.conn, nil
}

// Call isteği motora iletir ve hesapların durumunu tazeler. Motorun reddi *Error'dur.
func (b *Bridge) Call(ctx context.Context, method string, from From, params json.RawMessage) (json.RawMessage, error) {
	c, err := b.ready()
	if err != nil {
		return nil, err
	}
	res, err := c.call(ctx, callTimeout, method, &from, params)
	if err == nil && method != "balance.get" && method != "balance.week" {
		if err := b.readAccounts(ctx, c); err != nil { // yetki kararları yeni sınıra göre verilsin
			b.o.Log.Warn("hesapların durumu okunamadı", "err", err)
		}
	}
	return res, err
}

// Exchange bağlı bilgisayarların sürelerini motora verir ve aynı hesapların buradaki süresini döner.
// Eski motorda ErrUpdate.
func (b *Bridge) Exchange(ctx context.Context, peers []Use) ([]Use, error) {
	c, err := b.ready()
	if err != nil {
		return nil, err
	}
	if !b.Info().Shares {
		return nil, ErrUpdate
	}
	raw, err := c.call(ctx, callTimeout, methodSync, &From{Bridge: true}, map[string]any{"peers": peers})
	if err != nil {
		return nil, err
	}
	var r struct {
		Accounts []Use `json:"accounts"`
	}
	return r.Accounts, json.Unmarshal(raw, &r)
}

// Describe isteğin günlükteki metnidir; motora ulaşılamazsa boş.
func (b *Bridge) Describe(ctx context.Context, method string, params json.RawMessage) string {
	c, err := b.ready()
	if err != nil {
		return ""
	}
	raw, err := c.call(ctx, callTimeout, methodDescribe, &From{Bridge: true}, map[string]any{"method": method, "params": params})
	var r struct {
		Detail string `json:"detail"`
	}
	if err != nil || json.Unmarshal(raw, &r) != nil {
		b.o.Log.Warn("isteğin günlük metni alınamadı", "method", method, "err", err)
	}
	return r.Detail
}

// Run ctx bitene kadar bağlantıyı açık tutar.
func (b *Bridge) Run(ctx context.Context) {
	last := "" // aynı hata günlüğü doldurmasın
	for ctx.Err() == nil {
		c, err := b.o.Dial(ctx)
		if err == nil {
			if err = b.serve(ctx, c); err != nil && ctx.Err() == nil && err.Error() != last {
				last = err.Error()
				b.o.Log.Warn("Dijital denge motoruyla bağlantı bitti", "err", err)
			}
		}
		if ctx.Err() != nil {
			return
		}
		state := StateStopped
		if !b.o.Installed() {
			state = StateAbsent
			if moved, err := b.o.Moved(); err == nil && moved {
				b.setAccounts(Accounts{}) // kaldırıldı: sınır kalmadı
			}
		}
		b.setInfo(Info{State: state})
		select {
		case <-ctx.Done():
			return
		case <-time.After(redialEvery):
		}
	}
}

// setInfo durumu yazar; değiştiyse haber verir.
func (b *Bridge) setInfo(i Info) {
	b.mu.Lock()
	changed := b.info != i
	b.info = i
	b.mu.Unlock()
	if changed {
		b.o.StateChanged()
	}
}

func (b *Bridge) setAccounts(a Accounts) {
	b.mu.Lock()
	same := reflect.DeepEqual(b.accounts, a)
	b.accounts = a
	b.mu.Unlock()
	if same {
		return
	}
	raw, err := json.Marshal(a)
	if err == nil {
		err = os.WriteFile(b.o.File, raw, 0o600)
	}
	if err != nil {
		b.o.Log.Warn("hesapların durumu yazılamadı", "err", err)
	}
}

func (b *Bridge) readAccounts(ctx context.Context, c *link) error {
	raw, err := c.call(ctx, callTimeout, methodAccounts, &From{Bridge: true}, nil)
	if err != nil {
		return err
	}
	var a Accounts
	if err := json.Unmarshal(raw, &a); err != nil {
		return err
	}
	if slices.ContainsFunc(a.List, func(x Account) bool { return x.Shared }) {
		if err := b.readChild(ctx, c, &a); err != nil {
			return err
		}
	}
	b.setAccounts(a)
	return nil
}

// readChild ortak hesapları kimin kullandığını ekler. Motor yanıtlayamazsa son bilinen kalır.
func (b *Bridge) readChild(ctx context.Context, c *link, a *Accounts) error {
	raw, err := c.call(ctx, callTimeout, methodGet, &From{Admin: true}, nil)
	var fail *Error
	if err != nil && !errors.As(err, &fail) {
		return err
	}
	var full Accounts
	if err == nil {
		err = json.Unmarshal(raw, &full)
	}
	if err != nil {
		b.o.Log.Warn("ortak hesabı kimin kullandığı okunamadı", "err", err)
		full.List = b.Accounts()
	}
	for i, x := range a.List {
		if j := slices.IndexFunc(full.List, func(y Account) bool { return y.SID == x.SID }); x.Shared && j >= 0 {
			a.List[i].Child = full.List[j].Child
		}
	}
	return nil
}

func (b *Bridge) sendHost(ctx context.Context, c *link) error {
	b.hostMu.Lock()
	defer b.hostMu.Unlock()
	h := b.o.Host()
	h.Programs = append([]string{}, h.Programs...)
	if c.host != nil && reflect.DeepEqual(*c.host, h) {
		return nil
	}
	if _, err := c.call(ctx, callTimeout, methodHost, &From{Bridge: true}, h); err != nil {
		return err
	}
	c.host = &h
	return nil
}

// move eski veriyi motora bir kez verir. Daha önce taşındıysa motor yeniden kurulmuştur: baştan
// başlar, taşındığı günkü eski sınırlar geri gelmez.
func (b *Bridge) move(ctx context.Context, c *link, imported bool) error {
	moved, err := b.o.Moved()
	if err != nil {
		return err
	}
	if !imported {
		var data any = struct{}{}
		if !moved {
			if data, err = b.o.Export(); err != nil {
				return err
			}
		}
		if _, err := c.call(ctx, importTimeout, methodImport, &From{Bridge: true}, data); err != nil {
			return err
		}
		if !moved {
			b.o.Log.Info("süreler ve kurallar Dijital denge motoruna taşındı")
		}
	}
	if moved {
		return nil
	}
	return b.o.SetMoved()
}

// serve bağlantı kopana kadar sürer.
func (b *Bridge) serve(ctx context.Context, rwc io.ReadWriteCloser) error {
	c := newLink(rwc, b.o.Verify)
	defer c.close()
	defer context.AfterFunc(ctx, c.close)()
	raw, err := c.call(ctx, callTimeout, methodHello, &From{Bridge: true}, nil)
	if err != nil {
		return err
	}
	var h struct {
		Contract int      `json:"contract"`
		Min      int      `json:"minContract"`
		Engine   string   `json:"engine"`
		Imported bool     `json:"imported"`
		Features []string `json:"features"`
	}
	if err := json.Unmarshal(raw, &h); err != nil {
		return err
	}
	info := Info{State: StateReady, Engine: h.Engine, Shares: slices.Contains(h.Features, featureSync)}
	switch {
	case h.Contract < MinVersion:
		info.State, info.Update = StateUpdate, "engine"
	case h.Min > Version:
		info.State, info.Update = StateUpdate, "app"
	}
	if info.State == StateUpdate {
		b.setInfo(info)
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-c.done:
			return c.err
		}
	}
	c.version = min(h.Contract, Version)
	if err := b.move(ctx, c, h.Imported); err != nil {
		return err
	}
	if err := b.sendHost(ctx, c); err != nil {
		return err
	}
	if err := b.readAccounts(ctx, c); err != nil {
		return err
	}
	b.mu.Lock()
	b.conn = c
	b.mu.Unlock()
	defer func() {
		b.mu.Lock()
		b.conn = nil
		b.mu.Unlock()
	}()
	b.setInfo(info)
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-c.done:
			return c.err
		case <-b.poke:
			if err := b.sendHost(ctx, c); err != nil {
				return err
			}
		case <-c.wake:
			for _, m := range c.take() {
				if err := b.event(ctx, c, m); err != nil {
					return err
				}
			}
		}
	}
}

func (b *Bridge) event(ctx context.Context, c *link, m message) error {
	switch m.Event {
	case eventChanged:
		if err := b.readAccounts(ctx, c); err != nil {
			return err
		}
		b.o.Changed()
	case eventLog:
		var e Event
		if err := json.Unmarshal(m.Data, &e); err != nil {
			return errors.Join(errors.New("olay çözülemedi"), err)
		}
		b.o.Event(e)
	}
	return nil
}
