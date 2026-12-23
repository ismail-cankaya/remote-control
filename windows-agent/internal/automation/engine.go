package automation

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/netip"
	"os"
	"slices"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/secdir"
)

const (
	probeEvery = 20 * time.Second
	// maxGap'ten uzun ara, bilgisayarın uyuduğunu gösterir; o süre "ağda yok" sayılmaz.
	maxGap = 90 * time.Second
	// awayAfter süresince yanıt vermeyen cihaz "gitti" sayılır (dönüşünü anlamak için).
	awayAfter = 2 * time.Minute
	doTimeout = 20 * time.Second
)

// Cihazın ağdaki durumu.
const (
	Unknown = "unknown"
	Present = "present"
	Away    = "away"
	// Seen: adresi biliniyor, şu an yoklanmıyor.
	Seen = "seen"
)

// Probe sonuçları: ErrNoAnswer cihaz yok, başka hata "bilinmiyor" (ağ kapalı, uzak ağ).
var ErrNoAnswer = errors.New("yanıt yok")

// Options bağımlılıklardır.
type Options struct {
	Path string // automations.json
	// Probe adresin donanım kimliğini (MAC) sorar.
	Probe func(ip netip.Addr) (mac string, err error)
	// Do eylemi yapar.
	Do func(ctx context.Context, action string) error
	// Known eşleşmiş cihaz mı.
	Known func(clientID string) bool
	// Near cihaz başka yoldan (Bluetooth) bağlı, yani yakında mı; nil olabilir.
	Near func(clientID string) bool
	// Battery pil durumudur; pil yoksa ok=false. nil olabilir.
	Battery func() (percent int, onAC, ok bool)
	// Ran her çalışmadan sonra çağrılır (telefona haber); nil olabilir.
	Ran func(Entry)
	Now func() time.Time
	Log *slog.Logger
}

type address struct {
	IP  netip.Addr `json:"ip"`
	MAC string     `json:"mac"`
}

type file struct {
	Rules []Rule             `json:"rules"`
	Seen  map[string]address `json:"seen"`
}

type device struct {
	state    string
	lastSeen time.Time
}

// Engine kuralları saklar ve çalıştırır.
type Engine struct {
	o Options

	mu      sync.Mutex
	f       file
	devices map[string]*device
	// done: cihaz gittiğinden ya da pil azaldığından beri çalışmış kurallar.
	done    map[string]bool
	last    time.Time // önceki yoklama
	history []Entry
}

// Open kuralları okur; dosya yoksa boş başlar.
func Open(o Options) (*Engine, error) {
	if o.Now == nil {
		o.Now = time.Now
	}
	if o.Log == nil {
		o.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	e := &Engine{o: o, devices: map[string]*device{}, done: map[string]bool{}}
	b, err := os.ReadFile(o.Path)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return nil, err
	}
	if err == nil {
		if err := json.Unmarshal(b, &e.f); err != nil {
			return nil, fmt.Errorf("automations.json çözülemedi: %w", err)
		}
	}
	e.history = loadHistory(historyPath(o.Path))
	if e.f.Seen == nil {
		e.f.Seen = map[string]address{}
	}
	e.f.Rules = slices.DeleteFunc(e.f.Rules, func(r Rule) bool { _, err := r.clean(); return err != nil })
	return e, nil
}

// now, duvar saatidir: tekdüze saat uykuda durabilir.
func (e *Engine) now() time.Time { return e.o.Now().Round(0) }

// save e.mu altında çağrılır.
func (e *Engine) save(f file) error {
	b, err := json.MarshalIndent(f, "", "  ")
	if err != nil {
		return err
	}
	if err := secdir.WriteFileAtomic(e.o.Path, b, ""); err != nil {
		return err
	}
	e.f = f
	return nil
}

// Rules kuralların kopyasıdır.
func (e *Engine) Rules() []Rule {
	e.mu.Lock()
	defer e.mu.Unlock()
	return append([]Rule{}, e.f.Rules...)
}

// Presence, cihazın ağdaki durumudur.
func (e *Engine) Presence(clientID string) string {
	e.mu.Lock()
	defer e.mu.Unlock()
	if d := e.devices[clientID]; d != nil && d.state != Unknown {
		return d.state
	}
	if _, ok := e.f.Seen[clientID]; ok {
		return Seen
	}
	return Unknown
}

// Save kuralı ekler (ID boş) ya da değiştirir.
func (e *Engine) Save(r Rule) error {
	r, err := r.clean()
	if err != nil {
		return err
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	f := file{Rules: slices.Clone(e.f.Rules), Seen: e.f.Seen}
	if r.ID == "" {
		if len(f.Rules) >= MaxRules {
			return ErrTooMany
		}
		b := make([]byte, 8)
		_, _ = rand.Read(b)
		r.ID = hex.EncodeToString(b)
		f.Rules = append(f.Rules, r)
	} else {
		i := slices.IndexFunc(f.Rules, func(x Rule) bool { return x.ID == r.ID })
		if i < 0 {
			return ErrInvalid
		}
		f.Rules[i] = r
	}
	if err := e.save(f); err != nil {
		return err
	}
	// Koşul kaydederken zaten sağlanıyorsa kural hemen çalışmaz; bir dahaki sefer beklenir.
	switch r.Trigger.Kind {
	case TriggerLeft, TriggerArrived:
		d := e.devices[r.Trigger.ClientID]
		e.done[r.ID] = d == nil || d.state != Present
	case TriggerBattery:
		p, ac, ok := e.battery()
		e.done[r.ID] = ok && !ac && p <= r.Trigger.Percent
	}
	return nil
}

// Remove kuralı siler; yoksa etkisizdir.
func (e *Engine) Remove(id string) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	delete(e.done, id)
	return e.save(file{
		Rules: slices.DeleteFunc(slices.Clone(e.f.Rules), func(r Rule) bool { return r.ID == id }),
		Seen:  e.f.Seen,
	})
}

// Contact, eşleşmiş cihazın bağlandığı adresi öğrenir. Aynı ağda değilse (VPN) etkisizdir.
func (e *Engine) Contact(clientID, remoteAddr string) {
	ap, err := netip.ParseAddrPort(remoteAddr)
	if err != nil {
		return
	}
	ip := ap.Addr().Unmap().WithZone("")
	if !ip.Is4() || ip.IsLoopback() {
		return
	}
	go func() {
		mac, err := e.o.Probe(ip)
		if err != nil {
			return
		}
		e.mu.Lock()
		if a := (address{ip, mac}); e.f.Seen[clientID] != a {
			seen := map[string]address{}
			for k, v := range e.f.Seen {
				if e.o.Known(k) {
					seen[k] = v
				}
			}
			seen[clientID] = a
			if err := e.save(file{Rules: e.f.Rules, Seen: seen}); err != nil {
				e.o.Log.Warn("otomasyon: adres kaydedilemedi", "err", err)
			}
		}
		fire := e.found(clientID, e.now())
		e.mu.Unlock()
		e.run(fire)
	}()
}

// found e.mu altında çağrılır: cihaz ağda görüldü.
func (e *Engine) found(clientID string, now time.Time) (fire []Rule) {
	d := e.devices[clientID]
	if d == nil {
		d = &device{state: Unknown}
		e.devices[clientID] = d
	}
	back := d.state == Away
	d.state, d.lastSeen = Present, now
	for _, r := range e.f.Rules {
		if r.Trigger.ClientID != clientID {
			continue
		}
		delete(e.done, r.ID)
		if back && r.Enabled && r.Trigger.Kind == TriggerArrived {
			fire = append(fire, r)
		}
	}
	return fire
}

// missing e.mu altında çağrılır: cihaz yanıt vermedi.
func (e *Engine) missing(clientID string, now time.Time) (fire []Rule) {
	d := e.devices[clientID]
	if d == nil {
		d = &device{state: Unknown, lastSeen: now}
		e.devices[clientID] = d
	}
	gone := now.Sub(d.lastSeen)
	if d.state == Unknown {
		// Ajan açıldığında cihaz yoktu: gidişi görülmedi, "left" çalışmaz.
		if gone >= awayAfter {
			d.state = Away
			for _, r := range e.f.Rules {
				if r.Trigger.ClientID == clientID {
					e.done[r.ID] = true
				}
			}
		}
		return nil
	}
	if gone >= awayAfter {
		d.state = Away
	}
	for _, r := range e.f.Rules {
		if r.Enabled && r.Trigger.Kind == TriggerLeft && r.Trigger.ClientID == clientID && !e.done[r.ID] &&
			gone >= time.Duration(r.Trigger.Minutes)*time.Minute {
			e.done[r.ID] = true
			fire = append(fire, r)
		}
	}
	return fire
}

// Run ctx bitene dek yoklar.
func (e *Engine) Run(ctx context.Context) {
	t := time.NewTicker(probeEvery)
	defer t.Stop()
	for {
		e.tick()
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
	}
}

func (e *Engine) battery() (percent int, onAC, ok bool) {
	if e.o.Battery == nil {
		return 0, false, false
	}
	return e.o.Battery()
}

// HasBattery pil kuralı eklenebilir mi.
func (e *Engine) HasBattery() bool { _, _, ok := e.battery(); return ok }

// local e.mu altında çağrılır: saat ve pil kuralları.
func (e *Engine) local(now time.Time) (fire []Rule) {
	percent, ac, ok := e.battery()
	for _, r := range e.f.Rules {
		if !r.Enabled {
			continue
		}
		switch r.Trigger.Kind {
		case TriggerTime:
			if !e.last.IsZero() && r.Trigger.due(e.last, now) {
				fire = append(fire, r)
			}
		case TriggerBattery:
			switch {
			case !ok:
			case ac || percent > r.Trigger.Percent+5: // sınırda gidip gelirken yinelenmesin
				delete(e.done, r.ID)
			case percent <= r.Trigger.Percent && !e.done[r.ID]:
				e.done[r.ID] = true
				fire = append(fire, r)
			}
		}
	}
	return fire
}

func (e *Engine) tick() {
	now := e.now()
	e.mu.Lock()
	fire := e.local(now)
	if gap := now.Sub(e.last); !e.last.IsZero() && (gap > maxGap || gap < 0) {
		for _, d := range e.devices {
			d.lastSeen = now
		}
	}
	e.last = now
	targets := map[string]address{}
	for _, r := range e.f.Rules {
		if a, ok := e.f.Seen[r.Trigger.ClientID]; ok && r.Enabled && e.o.Known(r.Trigger.ClientID) {
			targets[r.Trigger.ClientID] = a
		}
	}
	// Yoklanmayan cihazın eski durumu sonradan eklenen kuralı yanıltmasın.
	for id := range e.devices {
		if _, ok := targets[id]; !ok {
			delete(e.devices, id)
		}
	}
	e.mu.Unlock()
	e.run(fire)

	var wg sync.WaitGroup
	for id, a := range targets {
		wg.Add(1)
		go func() {
			defer wg.Done()
			mac, err := e.o.Probe(a.IP)
			near := e.o.Near != nil && e.o.Near(id)
			now := e.now()
			e.mu.Lock()
			var fire []Rule
			switch {
			case e.f.Seen[id] != a: // yoklarken yeni adresinden bağlandı
			case err == nil && mac == a.MAC:
				fire = e.found(id, now)
			case near: // ağda değil ama Bluetooth'tan bağlı: gitmiş sayılmaz, süre işlemez
				if d := e.devices[id]; d != nil {
					d.lastSeen = now
				}
			case err == nil || errors.Is(err, ErrNoAnswer): // adres başka cihaza geçmiş ya da yanıt yok
				fire = e.missing(id, now)
			default: // bu bilgisayarın ağı yok: süre işlemez
				if d := e.devices[id]; d != nil {
					d.lastSeen = now
				}
			}
			e.mu.Unlock()
			e.run(fire)
		}()
	}
	wg.Wait()
}

func (e *Engine) run(rules []Rule) {
	for _, r := range rules {
		ctx, cancel := context.WithTimeout(context.Background(), doTimeout)
		err := e.o.Do(ctx, r.Action)
		cancel()
		if x := e.record(r, err); e.o.Ran != nil {
			e.o.Ran(x)
		}
		if err != nil {
			e.o.Log.Warn("otomasyon çalışmadı", "trigger", r.Trigger.Kind, "action", r.Action, "err", err)
			continue
		}
		e.o.Log.Info("otomasyon çalıştı", "trigger", r.Trigger.Kind, "action", r.Action)
	}
}
