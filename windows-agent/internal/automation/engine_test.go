package automation

import (
	"context"
	"errors"
	"net/netip"
	"path/filepath"
	"slices"
	"sync"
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
		Now:   func() time.Time { w.mu.Lock(); defer w.mu.Unlock(); return w.now },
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
