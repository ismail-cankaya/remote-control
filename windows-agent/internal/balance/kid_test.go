package balance

import (
	"context"
	"errors"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
)

func addKid(t *testing.T, r *rig, name string, minutes int) string {
	t.Helper()
	sid, err := r.SaveKid("", name, "5-7")
	if err != nil {
		t.Fatal(err)
	}
	if err := r.Save(context.Background(), sid, "", minutes, ActionDim); err != nil {
		t.Fatal(err)
	}
	return sid
}

func TestKidsShareOneAccount(t *testing.T) {
	r := shareParent(t)
	ayse, ali := addKid(t, r, "Ayşe", 5), addKid(t, r, " Ali ", 60)
	must := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	must(r.SetChildOnly(parent, true))
	must(r.SetChild(parent, true, ayse, false))
	own := r.of(parent).Used
	r.run(4 * time.Minute)
	if st := r.of(ayse); st.Used < 3*time.Minute || !st.Current || r.of(parent).Used != own || r.of(ali).Current {
		t.Fatalf("süre Ayşe'ye yazılmadı %+v", st)
	}
	// Kardeşinin süresine geçmek yetki ister.
	if err := r.SetChild(parent, true, ali, false); !errors.Is(err, authz.ErrAdminRequired) {
		t.Fatalf("yetkisiz geçiş: %v", err)
	}
	r.run(3 * time.Minute)
	if r.shade == nil || r.shade.rule != r.of(ayse).Rules[0].ID {
		t.Fatalf("Ayşe'nin süresi doldu: %+v", r.shade)
	}
	if err := r.Ask("", r.of(ayse).Rules[0].ID); err != nil {
		t.Fatalf("çocuk kendi sınırına ek süre isteyebilmeli: %v", err)
	}
	if err := r.Ask("", r.of(ali).Rules[0].ID); !errors.Is(err, ErrUnknown) {
		t.Fatalf("kardeşinin sınırına istek: %v", err)
	}
	must(r.SetChild(parent, true, ali, true))
	r.run(2 * tickEvery)
	if r.shade != nil || r.of(ali).Used == 0 {
		t.Fatal("Ali'nin süresi var, ekran açılmalı")
	}
	// Yeniden açılışta seçili çocuk ve süreler durur.
	r.open()
	withPasswords(t, r, false)
	r.run(tickEvery)
	if st := r.of(ali); !st.Current || !st.Kid || st.Name != "Ali" || st.Age != "5-7" || r.of(parent).Profile != ali {
		t.Fatalf("saklanmadı %+v", st)
	}
	// Ebeveyn kullanırken süre kimseye yazılmaz.
	must(r.SetChild(parent, false, "", true))
	used := r.of(ali).Used
	r.run(2 * time.Minute)
	if r.of(ali).Used != used || r.of(ali).Current || r.of(parent).Now.Reason != NowParent {
		t.Fatal("ebeveynin süresi Ali'ye yazıldı")
	}
	must(r.SetChild(parent, true, "", false)) // son seçilen
	if err := r.RemoveKid(ali); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	r.open()
	if r.accounts[ali] != nil || r.accounts[parent].profile != "" {
		t.Fatal("silinen profil kaldı")
	}
}

func TestKidOnOwnAccount(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	sid := addKid(t, r, "Ayşe", 5)
	if err := r.SetProfile(parent, sid); !errors.Is(err, ErrNoOtherAdmin) {
		t.Fatalf("tek yönetici çocuğa bağlandı: %v", err)
	}
	if err := r.SetProfile(kid, sid); err != nil {
		t.Fatal(err)
	}
	if !r.Limited(kid) || r.CanAdmin(kid) {
		t.Error("profil bağlı hesap sınırlı sayılmalı")
	}
	r.run(7 * time.Minute)
	if r.shade == nil {
		t.Fatal("profilin sınırı uygulanmadı")
	}
	if err := r.SetProfile(kid, ""); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("ayrılınca ekran açılmalı")
	}
	for name, err := range map[string]error{
		"boş ad": func() error { _, err := r.SaveKid("", "  ", ""); return err }(),
		"yaş":    func() error { _, err := r.SaveKid("", "Can", "99"); return err }(),
		"ters":   func() error { _, err := r.SaveKid("", `A\b`, ""); return err }(),
	} {
		if !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if _, err := r.SaveKid("", "ayşe", ""); !errors.Is(err, ErrName) {
		t.Errorf("aynı ad: %v", err)
	}
	if _, err := r.SaveKid(kid, "Can", ""); !errors.Is(err, ErrUnknown) {
		t.Errorf("Windows hesabı profil yapıldı: %v", err)
	}
	if err := r.Save(context.Background(), sid, "", 5, ActionLock); !errors.Is(err, ErrSharedAction) {
		t.Errorf("profilde kilit: %v", err)
	}
	if err := r.Share("x", sid, true, "", ""); err == nil {
		t.Error("profil ortak hesap yapıldı")
	}
}
