// Package netguard, ayrı kurulan Güvenlik ağı motoruyla konuşan köprüdür (ADR-0085). Motorun iç
// kodunu kullanmaz; aradaki tek bağ protocol/netguard'daki sözleşmedir.
package netguard

import (
	"bufio"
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
	// Version, köprünün konuştuğu sözleşme sürümüdür; MinVersion desteklediği en eskisi.
	Version    = 1
	MinVersion = 1

	maxMessage  = 1 << 20
	redialEvery = 5 * time.Second
	callTimeout = 10 * time.Second
	// lostAfter: motor bu kadar süre bulunamazsa yöneticiye bildirilir (güncelleme daha kısa sürer).
	lostAfter = 90 * time.Second

	featurePerson = "person"
)

// Köprünün kendi istekleri ve motorun olayları; öteki metotlar olduğu gibi iletilir.
const (
	methodHello   = "netguard.hello"
	methodDevices = "netguard.devices"
	methodPerson  = "netguard.person"
	eventChanged  = "netguard.changed"
	eventAlert    = "netguard.alert"
)

// Motorun bağlantı durumu.
const (
	StateAbsent  = "absent"  // kurulu değil
	StateStopped = "stopped" // kurulu, çalışmıyor
	StateUpdate  = "update"  // sözleşme sürümleri uyuşmuyor; motorun kuralları çalışır
	StateReady   = "ready"
)

// Uyarılar (Options.Alert). Motorun kendi uyarıları da aynı yoldan gelir.
const (
	AlertStopped = "stopped"
	AlertRemoved = "removed"
)

var (
	// ErrNoEngine: motora ulaşılamıyor.
	ErrNoEngine = errors.New("netguard: motor çalışmıyor")
	// ErrUpdate: sözleşme sürümleri uyuşmuyor.
	ErrUpdate = errors.New("netguard: sürümler uyuşmuyor")
)

// From isteği yapandır; motor yetkiyi buna göre denetler.
type From struct {
	ID     string `json:"id,omitempty"`
	Name   string `json:"name,omitempty"`
	Local  bool   `json:"local,omitempty"`
	Proof  bool   `json:"proof,omitempty"`
	Bridge bool   `json:"bridge,omitempty"`
}

// Error motorun hatasıdır.
type Error struct {
	Code    string         `json:"code"`
	Message string         `json:"message"`
	Data    map[string]any `json:"data,omitempty"`
}

func (e *Error) Error() string { return "netguard: " + e.Code + ": " + e.Message }

type message struct {
	V      int             `json:"v"`
	ID     int64           `json:"id,omitempty"`
	Method string          `json:"method,omitempty"`
	From   *From           `json:"from,omitempty"`
	Params json.RawMessage `json:"params,omitempty"`
	Result json.RawMessage `json:"result,omitempty"`
	Error  *Error          `json:"error,omitempty"`
	Event  string          `json:"event,omitempty"`
	Data   json.RawMessage `json:"data,omitempty"`
}

// Device eşleşmiş kumandadır.
type Device struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

// Person bilgisayarı kullanabilen kişidir: Windows hesabı ya da çocuk profili.
type Person struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Kid  bool   `json:"kid,omitempty"`
}

// People, profillerin bağlanacağı kişiler ve ekrandakidir (bir hesap ve bir çocuk olabilir).
type People struct {
	List    []Person `json:"people"`
	Current []string `json:"current"`
}

// Info motorun durumudur.
type Info struct {
	State string
	// Update: hangisi güncellenmeli, "engine" ya da "app" (StateUpdate).
	Update   string
	Engine   string // motorun sürümü
	Features []string
}

// Options köprünün bağımlılıklarıdır.
type Options struct {
	Dial      func(ctx context.Context) (io.ReadWriteCloser, error)
	Installed func() bool
	// Paired eşleşmiş cihazlardır; motor eşleşmesi kalkan yöneticiyi çıkarır.
	Paired func() []Device
	// People dijital dengedeki kişilerdir; nil olabilir.
	People func() People
	// Changed: durum, kurallar ya da yönetici değişti. to: haber verilecek kumandalar.
	Changed func(to []string)
	// Alert yöneticilere bildirilecek olaydır.
	Alert func(to []string, what string)
	// File, motor çalışmazken de bildirimin kime gideceğini bilmek içindir (yalnız kimlikler).
	File string
	Log  *slog.Logger
}

// Bridge motora tek bağlantıyı açık tutar.
type Bridge struct {
	o    Options
	poke chan struct{}

	mu       sync.Mutex
	info     Info
	conn     *link
	managers []string
	person   People
	hasPers  bool
}

// New kurar; Run'a kadar bağlanmaz.
func New(o Options) *Bridge {
	if o.Log == nil {
		o.Log = slog.New(slog.DiscardHandler)
	}
	b := &Bridge{o: o, poke: make(chan struct{}, 1), info: Info{State: StateAbsent}}
	if o.File != "" {
		if raw, err := os.ReadFile(o.File); err == nil {
			var f struct {
				Managers []string `json:"managers"`
			}
			if json.Unmarshal(raw, &f) == nil {
				b.managers = f.Managers
			}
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

// IsManager: kumanda kuralları görebilir.
func (b *Bridge) IsManager(id string) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	return id != "" && slices.Contains(b.managers, id)
}

// Refresh eşleşmeler ya da ekrandaki kişi değişince çağrılır.
func (b *Bridge) Refresh() {
	select {
	case b.poke <- struct{}{}:
	default:
	}
}

// Run ctx bitene kadar bağlantıyı açık tutar.
func (b *Bridge) Run(ctx context.Context) {
	lostSince, told := time.Now(), false
	for ctx.Err() == nil {
		c, err := b.o.Dial(ctx)
		if err == nil {
			err = b.serve(ctx, c)
			if err != nil && ctx.Err() == nil {
				b.o.Log.Warn("Güvenlik ağı motoruyla bağlantı bitti", "err", err)
			}
			lostSince, told = time.Now(), false
		}
		if ctx.Err() != nil {
			return
		}
		state, what := StateAbsent, AlertRemoved
		if b.o.Installed() {
			state, what = StateStopped, AlertStopped
		}
		b.setInfo(Info{State: state})
		if !told && time.Since(lostSince) >= lostAfter {
			told = true
			to := b.known()
			if len(to) > 0 {
				b.o.Alert(to, what)
			}
			if state == StateAbsent {
				b.setManagers(nil) // kaldırıldı; her açılışta yeniden bildirilmesin
			}
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(redialEvery):
		}
	}
}

func (b *Bridge) known() []string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return slices.Clone(b.managers)
}

// setInfo durumu yazar; değiştiyse yöneticilere haber verir.
func (b *Bridge) setInfo(i Info) {
	b.mu.Lock()
	changed := !reflect.DeepEqual(b.info, i)
	b.info = i
	b.mu.Unlock()
	if changed {
		b.o.Changed(b.known())
	}
}

func (b *Bridge) setManagers(ids []string) {
	b.mu.Lock()
	old := b.managers
	same := slices.Equal(old, ids)
	b.managers = ids
	b.mu.Unlock()
	if same {
		return
	}
	if b.o.File != "" {
		raw, _ := json.Marshal(map[string]any{"managers": append([]string{}, ids...)})
		if err := os.WriteFile(b.o.File, raw, 0o600); err != nil {
			b.o.Log.Warn("yönetici kimlikleri yazılamadı", "err", err)
		}
	}
	b.o.Changed(append(slices.Clone(old), ids...)) // görevi biten de öğrensin
}

// serve bağlantı kopana kadar sürer.
func (b *Bridge) serve(ctx context.Context, rwc io.ReadWriteCloser) error {
	c := newLink(rwc, func(event string, data json.RawMessage) { b.event(event, data) })
	defer c.close()
	defer context.AfterFunc(ctx, c.close)()
	raw, err := c.call(ctx, methodHello, From{Bridge: true}, nil)
	if err != nil {
		return err
	}
	var h struct {
		Contract int      `json:"contract"`
		Min      int      `json:"minContract"`
		Engine   string   `json:"engine"`
		Features []string `json:"features"`
	}
	if err := json.Unmarshal(raw, &h); err != nil {
		return err
	}
	info := Info{State: StateReady, Engine: h.Engine, Features: h.Features}
	switch {
	case h.Contract < MinVersion:
		info.State, info.Update = StateUpdate, "engine"
	case h.Min > Version:
		info.State, info.Update = StateUpdate, "app"
	}
	if info.State == StateReady {
		c.version = min(h.Contract, Version)
		if err := b.sendDevices(ctx, c); err != nil {
			return err
		}
		b.mu.Lock()
		b.conn, b.hasPers = c, false
		b.mu.Unlock()
		defer func() {
			b.mu.Lock()
			b.conn = nil
			b.mu.Unlock()
		}()
		b.sendPerson(ctx, c, h.Features)
	}
	b.setInfo(info)
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-c.done:
			return c.err
		case <-b.poke:
			if info.State != StateReady {
				continue
			}
			if err := b.sendDevices(ctx, c); err != nil {
				return err
			}
			b.sendPerson(ctx, c, h.Features)
		}
	}
}

func (b *Bridge) sendDevices(ctx context.Context, c *link) error {
	list := append([]Device{}, b.o.Paired()...)
	raw, err := c.call(ctx, methodDevices, From{Bridge: true}, map[string]any{"paired": list})
	if err != nil {
		return err
	}
	var r struct {
		Managers []string `json:"managers"`
	}
	if err := json.Unmarshal(raw, &r); err != nil {
		return err
	}
	b.setManagers(r.Managers)
	return nil
}

func (b *Bridge) sendPerson(ctx context.Context, c *link, features []string) {
	if b.o.People == nil || !slices.Contains(features, featurePerson) {
		return
	}
	p := b.o.People()
	p.List, p.Current = append([]Person{}, p.List...), append([]string{}, p.Current...)
	b.mu.Lock()
	same := b.hasPers && reflect.DeepEqual(b.person, p)
	b.mu.Unlock()
	if same {
		return
	}
	if _, err := c.call(ctx, methodPerson, From{Bridge: true}, p); err != nil {
		b.o.Log.Warn("ekrandaki kişi motora bildirilemedi", "err", err)
		return
	}
	b.mu.Lock()
	b.person, b.hasPers = p, true
	b.mu.Unlock()
}

func (b *Bridge) event(event string, data json.RawMessage) {
	switch event {
	case eventChanged:
		b.Refresh() // yönetici değişmiş olabilir
		b.o.Changed(b.known())
	case eventAlert:
		var a struct {
			What string `json:"what"`
		}
		if json.Unmarshal(data, &a) == nil && a.What != "" && len(a.What) <= 40 {
			if to := b.known(); len(to) > 0 {
				b.o.Alert(to, a.What)
			}
		}
	}
}

// Call isteği motora iletir. Motorun reddi *Error'dur.
func (b *Bridge) Call(ctx context.Context, method string, from From, params any) (json.RawMessage, error) {
	b.mu.Lock()
	c, state := b.conn, b.info.State
	b.mu.Unlock()
	if state == StateUpdate {
		return nil, ErrUpdate
	}
	if c == nil {
		return nil, ErrNoEngine
	}
	return c.call(ctx, method, from, params)
}

// link tek bağlantıdır: satır başına bir JSON zarfı.
type link struct {
	rwc     io.ReadWriteCloser
	version int
	event   func(string, json.RawMessage)
	done    chan struct{}
	once    sync.Once

	wmu sync.Mutex

	mu   sync.Mutex
	next int64
	wait map[int64]chan message
	err  error
}

func newLink(rwc io.ReadWriteCloser, event func(string, json.RawMessage)) *link {
	c := &link{rwc: rwc, version: Version, event: event, done: make(chan struct{}), wait: map[int64]chan message{}}
	go c.read()
	return c
}

func (c *link) close() { c.once.Do(func() { c.rwc.Close() }) }

func (c *link) read() {
	sc := bufio.NewScanner(c.rwc)
	sc.Buffer(make([]byte, 0, 4096), maxMessage+1)
	for sc.Scan() {
		var m message
		if err := json.Unmarshal(sc.Bytes(), &m); err != nil {
			continue
		}
		if m.Event != "" {
			c.event(m.Event, m.Data)
			continue
		}
		c.mu.Lock()
		w := c.wait[m.ID]
		delete(c.wait, m.ID)
		c.mu.Unlock()
		if w != nil {
			w <- m
		}
	}
	c.mu.Lock()
	if c.err = sc.Err(); c.err == nil {
		c.err = io.EOF
	}
	c.mu.Unlock()
	c.close()
	close(c.done)
}

func (c *link) call(ctx context.Context, method string, from From, params any) (json.RawMessage, error) {
	ctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	var raw json.RawMessage
	if params != nil {
		var err error
		if raw, err = json.Marshal(params); err != nil {
			return nil, err
		}
	}
	w := make(chan message, 1)
	c.mu.Lock()
	c.next++
	id := c.next
	c.wait[id] = w
	c.mu.Unlock()
	defer func() {
		c.mu.Lock()
		delete(c.wait, id)
		c.mu.Unlock()
	}()
	b, err := json.Marshal(message{V: c.version, ID: id, Method: method, From: &from, Params: raw})
	if err != nil {
		return nil, err
	}
	if len(b) >= maxMessage {
		return nil, &Error{Code: "invalid", Message: "istek çok büyük"}
	}
	c.wmu.Lock()
	_, err = c.rwc.Write(append(b, '\n'))
	c.wmu.Unlock()
	if err != nil {
		return nil, errors.Join(ErrNoEngine, err)
	}
	select {
	case m := <-w:
		if m.Error != nil {
			return nil, m.Error
		}
		return m.Result, nil
	case <-c.done:
		return nil, ErrNoEngine
	case <-ctx.Done():
		return nil, errors.Join(ErrNoEngine, ctx.Err())
	}
}
