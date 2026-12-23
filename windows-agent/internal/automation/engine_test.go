package automation

import (
	"context"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

type world struct {
	mu    sync.Mutex
	now   time.Time
	mac   string // "": yanıt yok
	err   error
	did   []string
	doErr error
	known bool

	percent int // 0: pil yok
	ac      bool
}

func (w *world) set(fn func()) { w.mu.Lock(); defer w.mu.Unlock(); fn() }

func (w *world) actions() []string { w.mu.Lock(); defer w.mu.Unlock(); return slices.Clone(w.did) }

func open(t *testing.T, path string, w *world) *Engine {
	t.Helper()
	e, err := Open(Options{
		Path: path,
		Probe: func(netip.Addr) (string, error) {
			w.mu.Lock()
			defer w.mu.Unlock()
			if w.err != nil {
				return "", w.err
			}
			if w.mac == "" {
				return "", ErrNoAnswer
			}
			return w.mac, nil
		},
		Do: func(_ context.Context, a string) error {
			w.mu.Lock()
			defer w.mu.Unlock()
			w.did = append(w.did, a)
			return w.doErr
		},
		Known: func(string) bool { w.mu.Lock(); defer w.mu.Unlock(); return w.known },
		Battery: func() (int, bool, bool) {
			w.mu.Lock()
			defer w.mu.Unlock()
			return w.percent, w.ac, w.percent > 0
		},
		Now: func() time.Time { w.mu.Lock(); defer w.mu.Unlock(); return w.now },
	})
	if err != nil {
		t.Fatal(err)
	}
	return e
}

func start(t *testing.T) (*Engine, *world, string) {
	w := &world{now: time.Date(2026, 12, 23, 10, 0, 0, 0, time.UTC), mac: "aa", known: true}
	p := filepath.Join(t.TempDir(), "automations.json")
	return open(t, p, w), w, p
}

func (w *world) pass(e *Engine, d time.Duration) {
	for end := w.now.Add(d); w.now.Before(end); {
		w.set(func() { w.now = w.now.Add(probeEvery) })
		e.tick()
	}
}

func contact(t *testing.T, e *Engine) {
	t.Helper()
	e.Contact("tel", "192.168.1.30:50000")
	for range 200 {
		if e.Presence("tel") == Present {
			return
		}
		time.Sleep(5 * time.Millisecond)
	}
	t.Fatal("cihaz öğrenilmedi")
}

var (
	lock5  = Rule{Enabled: true, Trigger: Trigger{Kind: TriggerLeft, ClientID: "tel", Minutes: 5}, Action: ActionLock}
	unmute = Rule{Enabled: true, Trigger: Trigger{Kind: TriggerArrived, ClientID: "tel"}, Action: ActionUnmute}
)

func TestAğdanÇıkınca(t *testing.T) {
	e, w, path := start(t)
	contact(t, e)
	for _, r := range []Rule{lock5, unmute} {
		if err := e.Save(r); err != nil {
			t.Fatal(err)
		}
	}
	w.pass(e, 10*time.Minute)
	w.set(func() { w.mac = "" })
	w.pass(e, 4*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("erken: %v", got)
	}
	w.pass(e, 30*time.Minute)
	if got := w.actions(); !slices.Equal(got, []string{ActionLock}) { // bir kez
		t.Fatalf("çıkış: %v", got)
	}
	w.set(func() { w.mac = "aa" })
	w.pass(e, time.Minute)
	if got := w.actions(); !slices.Equal(got, []string{ActionLock, ActionUnmute}) {
		t.Fatalf("dönüş: %v", got)
	}
	// Adres başka cihaza geçti: telefon yok sayılır.
	w.set(func() { w.mac = "bb" })
	w.pass(e, 6*time.Minute)
	if got := w.actions(); len(got) != 3 {
		t.Fatalf("başka MAC: %v", got)
	}

	// Yeniden açılış: cihaz yokken kural çalışmaz, dönüşü çalışır.
	w.set(func() { w.did, w.mac = nil, "" })
	e = open(t, path, w)
	if len(e.Rules()) != 2 {
		t.Fatalf("kurallar kalıcı değil: %v", e.Rules())
	}
	w.pass(e, 20*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("açılışta: %v", got)
	}
	w.set(func() { w.mac = "aa" })
	w.pass(e, time.Minute)
	if got := w.actions(); !slices.Equal(got, []string{ActionUnmute}) {
		t.Fatalf("açılıştan sonra dönüş: %v", got)
	}
}

func TestYanlışAlarmYok(t *testing.T) {
	e, w, _ := start(t)
	contact(t, e)
	if err := e.Save(lock5); err != nil {
		t.Fatal(err)
	}
	// Kısa kesinti.
	w.set(func() { w.mac = "" })
	w.pass(e, 4*time.Minute)
	w.set(func() { w.mac = "aa" })
	w.pass(e, time.Minute)
	// Bilgisayarın ağı kesik.
	w.set(func() { w.err = errors.New("ağ yok") })
	w.pass(e, time.Hour)
	w.set(func() { w.err = nil })
	w.pass(e, time.Minute)
	// Bilgisayar uyudu; uyanınca telefon hemen yanıt vermiyor.
	w.set(func() { w.now, w.mac = w.now.Add(8*time.Hour), "" })
	w.pass(e, 4*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("yanlış alarm: %v", got)
	}
	// Eşleşmesi kaldırılan ve kapalı kural çalışmaz.
	w.set(func() { w.known = false })
	w.pass(e, time.Hour)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("eşleşmemiş: %v", got)
	}
}

func TestYokkenEklenenKural(t *testing.T) {
	e, w, _ := start(t)
	contact(t, e)
	w.set(func() { w.mac = "" })
	if err := e.Save(unmute); err != nil { // yoklanması için bir kural
		t.Fatal(err)
	}
	w.pass(e, 10*time.Minute)
	if err := e.Save(lock5); err != nil {
		t.Fatal(err)
	}
	w.pass(e, 10*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("eklenir eklenmez çalıştı: %v", got)
	}
	off := e.Rules()[0]
	off.Enabled = false
	if err := e.Save(off); err != nil {
		t.Fatal(err)
	}
	w.set(func() { w.mac = "aa" })
	w.pass(e, time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("kapalı kural çalıştı: %v", got)
	}
}

func TestEskiDurumYanıltmaz(t *testing.T) {
	e, w, _ := start(t)
	contact(t, e)
	w.set(func() { w.mac = "" })
	w.pass(e, time.Hour) // kural yokken gitti
	if got := e.Presence("tel"); got != Seen {
		t.Fatalf("durum = %s", got)
	}
	if err := e.Save(lock5); err != nil {
		t.Fatal(err)
	}
	w.pass(e, time.Hour)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("eski durumla çalıştı: %v", got)
	}
}

func TestKuralDenetimi(t *testing.T) {
	e, _, _ := start(t)
	for _, r := range []Rule{
		{},
		{Trigger: Trigger{Kind: "komut"}, Action: ActionLock},
		{Trigger: Trigger{Kind: TriggerLeft, Minutes: 5}, Action: ActionLock},
		{Trigger: Trigger{Kind: TriggerLeft, ClientID: "a", Minutes: 1}, Action: ActionLock},
		{Trigger: Trigger{Kind: TriggerLeft, ClientID: "a", Minutes: 5}, Action: "cmd.exe"},
		{Trigger: Trigger{Kind: TriggerArrived, ClientID: "a"}, Action: ActionLock},
		{ID: "yok", Trigger: Trigger{Kind: TriggerArrived, ClientID: "a"}, Action: ActionMute},
	} {
		if err := e.Save(r); !errors.Is(err, ErrInvalid) {
			t.Errorf("%+v: %v", r, err)
		}
	}
	for range MaxRules {
		if err := e.Save(lock5); err != nil {
			t.Fatal(err)
		}
	}
	if err := e.Save(lock5); !errors.Is(err, ErrTooMany) {
		t.Fatalf("sınır: %v", err)
	}
	if err := e.Remove(e.Rules()[0].ID); err != nil || len(e.Rules()) != MaxRules-1 {
		t.Fatalf("silme: %v", err)
	}
}

func TestSaatKuralı(t *testing.T) {
	e, w, _ := start(t) // 23 Aralık 2026 çarşamba, 10.00
	r := Rule{Enabled: true, Trigger: Trigger{Kind: TriggerTime, Time: "23:59", Days: []int{4, 3, 3}}, Action: ActionShutdown}
	if err := e.Save(r); err != nil {
		t.Fatal(err)
	}
	if d := e.Rules()[0].Trigger.Days; !slices.Equal(d, []int{3, 4}) {
		t.Fatalf("günler = %v", d)
	}
	w.pass(e, 13*time.Hour+58*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("erken: %v", got)
	}
	w.pass(e, 5*time.Minute)
	if got := w.actions(); len(got) != 1 {
		t.Fatalf("çarşamba: %v", got)
	}
	w.pass(e, 48*time.Hour) // perşembe çalışır, cuma çalışmaz
	if got := w.actions(); len(got) != 2 {
		t.Fatalf("perşembe, cuma: %v", got)
	}
	// Saat uykuda geçti: uyanınca çalışmaz.
	w.set(func() { w.now = time.Date(2026, 12, 30, 22, 0, 0, 0, time.UTC) })
	e.tick()
	w.set(func() { w.now = w.now.Add(10 * time.Hour) })
	e.tick()
	if got := w.actions(); len(got) != 2 {
		t.Fatalf("uykudan sonra: %v", got)
	}
}

func TestGeceYarısı(t *testing.T) {
	tr := Trigger{Kind: TriggerTime, Time: "23:59", Days: []int{3}}
	late := time.Date(2026, 12, 24, 0, 0, 5, 0, time.UTC)
	if !tr.due(late.Add(-70*time.Second), late) {
		t.Fatal("gece yarısını aşan yoklama kaçırdı")
	}
}

func TestPilKuralı(t *testing.T) {
	e, w, _ := start(t)
	w.set(func() { w.percent = 18 })
	r := Rule{Enabled: true, Trigger: Trigger{Kind: TriggerBattery, Percent: 20}, Action: ActionSleep}
	if err := e.Save(r); err != nil || !e.HasBattery() {
		t.Fatal(err)
	}
	w.pass(e, time.Minute)
	if got := w.actions(); len(got) != 0 { // eklenirken zaten azdı
		t.Fatalf("eklenir eklenmez: %v", got)
	}
	w.set(func() { w.ac = true })
	w.pass(e, time.Minute)
	w.set(func() { w.ac = false })
	w.pass(e, time.Minute)
	for _, p := range []int{19, 21, 20} {
		w.set(func() { w.percent = p })
		w.pass(e, time.Minute)
	}
	if got := w.actions(); !slices.Equal(got, []string{ActionSleep}) {
		t.Fatalf("pil: %v", got)
	}
	w.set(func() { w.percent = 0 })
	w.pass(e, time.Minute)
	if e.HasBattery() || len(w.actions()) != 1 {
		t.Fatal("pilsiz bilgisayar")
	}
	for _, bad := range []Trigger{
		{Kind: TriggerBattery, Percent: 4}, {Kind: TriggerBattery, Percent: 51},
		{Kind: TriggerTime, Time: "24:00", Days: []int{1}}, {Kind: TriggerTime, Time: "9:00", Days: []int{1}},
		{Kind: TriggerTime, Time: "09:00"}, {Kind: TriggerTime, Time: "09:00", Days: []int{0}}, {Kind: TriggerTime, Time: "09:00", Days: []int{8}},
	} {
		if err := e.Save(Rule{Trigger: bad, Action: ActionSleep}); !errors.Is(err, ErrInvalid) {
			t.Errorf("%+v: %v", bad, err)
		}
	}
}

func TestGeçmiş(t *testing.T) {
	e, w, path := start(t)
	var ran []Entry
	e.o.Ran = func(x Entry) { ran = append(ran, x) }
	if err := e.Save(lock5); err != nil {
		t.Fatal(err)
	}
	r := e.Rules()[0]
	e.run([]Rule{r})
	w.set(func() { w.doErr = fmt.Errorf("x: %w", ErrNoSession) })
	e.run([]Rule{r})
	w.set(func() { w.doErr = errors.New("bozuk") })
	e.run([]Rule{r})
	e = open(t, path, w) // kalıcı
	h := e.History()
	if len(h) != 3 || h[0].Error != "failed" || h[1].Error != "no_session" || h[2].Error != "" || h[2].Trigger.ClientID != "tel" || len(ran) != 3 {
		t.Fatalf("geçmiş = %+v, haber = %d", h, len(ran))
	}
	w.set(func() { w.doErr = nil })
	for range maxHistory + 5 {
		e.run([]Rule{r})
	}
	if h := e.History(); len(h) != maxHistory || h[maxHistory-1].Error != "" {
		t.Fatalf("sınır: %d", len(h))
	}
	if err := os.WriteFile(historyPath(path), []byte("{bozuk"), 0o600); err != nil {
		t.Fatal(err)
	}
	if e := open(t, path, w); len(e.History()) != 0 || len(e.Rules()) != 1 {
		t.Fatal("bozuk geçmiş kuralları durdurdu")
	}
}

func TestBluetoothtanBagliysaGitmisSayilmaz(t *testing.T) {
	e, w, _ := start(t)
	var near atomic.Bool
	e.o.Near = func(id string) bool { return id == "tel" && near.Load() }
	contact(t, e)
	if err := e.Save(lock5); err != nil {
		t.Fatal(err)
	}
	near.Store(true)
	w.set(func() { w.mac = "" }) // Wi-Fi kapandı, Bluetooth'a geçti
	w.pass(e, 30*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("yanındayken: %v", got)
	}
	near.Store(false)
	w.pass(e, 4*time.Minute)
	if got := w.actions(); len(got) != 0 {
		t.Fatalf("süre baştan sayılmadı: %v", got)
	}
	w.pass(e, 2*time.Minute)
	if got := w.actions(); !slices.Equal(got, []string{ActionLock}) {
		t.Fatalf("gidince: %v", got)
	}
}
