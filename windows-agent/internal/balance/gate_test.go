package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

var (
	toy   = App{Keys: []string{"file:oyun"}, Name: "Oyun"}
	study = App{Keys: []string{"start:ders", "file:ders"}, Name: "Ders"}
	surf  = App{Keys: []string{"file:tarayici"}, Name: "Tarayıcı"}
)

func (r *rig) see(a App) *Shade {
	r.t.Helper()
	r.front(a)
	r.run(tickEvery)
	return r.shade
}

func (r *rig) gateApp(id, rule string) {
	r.t.Helper()
	if err := r.SetAppRule(context.Background(), kid, id, rule); err != nil {
		r.t.Fatalf("%s %s: %v", id, rule, err)
	}
}

func TestBlockedApp(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("aile1234")
	if r.see(toy) != nil {
		t.Fatal("engelsiz uygulama kararmamalı")
	}
	r.gateApp("file:oyun", AppBlocked)
	if v := r.see(toy); v == nil || !v.Blocked || v.App != "Oyun" || v.Password != PasswordParent {
		t.Fatalf("kararmadı %+v", v)
	}
	if st := r.of(kid); st.Now.Reason != NowBlocked || st.Now.App != "Oyun" || !st.Limited {
		t.Errorf("durum %+v", st.Now)
	}
	if !r.AnyLimits() || !r.Limited(kid) {
		t.Error("kapalı uygulaması olan hesap sınırlı sayılmalı")
	}
	used := r.of(kid).Used
	r.run(time.Minute)
	if r.of(kid).Used-used > tickEvery {
		t.Error("kapalıyken süre işledi")
	}
	if r.see(surf) != nil {
		t.Fatal("öteki uygulamada açılmalı")
	}
	// Parolayla yarım saat.
	r.see(toy)
	r.input(ShadeInput{Password: "aile1234"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHalfHour}, PadDone)
	if r.see(toy) != nil {
		t.Fatal("parola açmalı")
	}
	r.run(29 * time.Minute)
	if r.shade != nil {
		t.Fatal("yarım saat dolmadı")
	}
	r.run(2 * time.Minute)
	if r.shade == nil {
		t.Fatal("izin bitmeliydi")
	}
	r.open() // kalıcı
	if r.see(toy) == nil {
		t.Fatal("engel yeniden açılışta kayboldu")
	}
	r.gateApp("file:oyun", "")
	if r.see(toy) != nil || r.AnyLimits() {
		t.Fatal("engel kalkmadı")
	}
}

func TestOnlyAllowedApps(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{"start:ders": study}
	r.gateApp("start:ders", AppAllowed)
	if err := r.SetGate(kid, GateAllow); err != nil {
		t.Fatal(err)
	}
	explorer := App{Keys: []string{"file:explorer"}, Name: "Dosya Gezgini", System: true}
	for _, a := range []App{study, explorer} {
		if v := r.see(a); v != nil {
			t.Errorf("%s kapalı: %+v", a.Name, v)
		}
	}
	r.act.App = nil // masaüstü
	r.run(tickEvery)
	if r.shade != nil {
		t.Error("masaüstü karardı")
	}
	if v := r.see(toy); v == nil || !v.Blocked {
		t.Error("izinsiz uygulama açıldı")
	}
	// İzinli uygulamanın öteki adı yetmez: tarayıcıdan kurulan uygulama tarayıcıyı açmaz.
	if r.see(App{Keys: []string{"file:ders"}, Name: "Ders"}) == nil {
		t.Error("yalnız ikinci adı tutan uygulama açıldı")
	}
	// Yardımcı kapatılınca SYSTEM süreci bakar.
	r.helper, r.raw = false, func() (*App, bool) { a := toy; return &a, true }
	r.run(tickEvery)
	if r.shade == nil {
		t.Error("yardımcı kapalıyken açıldı")
	}
	r.raw = func() (*App, bool) { a := App{Keys: []string{"file:ders"}, Name: "ders"}; return &a, true }
	r.run(tickEvery)
	if r.shade != nil {
		t.Error("yardımcı kapalıyken izinli uygulama kapandı")
	}
	r.helper = true
	// Sistem uygulaması da engellenebilir.
	r.see(explorer)
	r.gateApp("file:explorer", AppBlocked)
	if r.see(explorer) == nil {
		t.Error("engellenen sistem uygulaması açık")
	}
	if err := r.SetGate(kid, "yok"); !errors.Is(err, ErrInvalid) {
		t.Errorf("geçersiz: %v", err)
	}
	// Tek yönetici kendini kilitleyemez; ortak hesap yapılırsa olur.
	if err := r.SetGate(parent, GateAllow); !errors.Is(err, ErrNoOtherAdmin) {
		t.Errorf("tek yönetici: %v", err)
	}
	if err := r.SetAppRule(context.Background(), parent, "file:oyun", AppBlocked); !errors.Is(err, ErrNoOtherAdmin) {
		t.Errorf("tek yönetici engel: %v", err)
	}
}

// Süresi dolan bilgisayarda kapalı uygulama ekranı süre ekranının yerine geçmez.
func TestLimitBeforeGate(t *testing.T) {
	r := newRig(t)
	r.see(toy)
	r.gateApp("file:oyun", AppBlocked)
	r.see(surf)
	r.limit(1, ActionDim)
	r.run(5 * time.Minute)
	if v := r.see(toy); v == nil || v.Blocked || v.App != "" {
		t.Errorf("süre ekranı olmalı %+v", v)
	}
}
