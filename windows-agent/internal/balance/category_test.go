package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestGuessCategory(t *testing.T) {
	for _, c := range []struct{ key, name, want string }{
		{"steam:42", "Bir Oyun", CategoryGame},
		{"epic:x", "Başka", CategoryGame},
		{"start:Microsoft.MinecraftUWP_8wekyb", "Minecraft for Windows", CategoryGame},
		{"file:roblox corporation|roblox", "Roblox Player", CategoryGame},
		{"start:Chrome._crx_a", "YouTube", CategoryVideo},
		{"exe:vlc.exe", "", CategoryVideo},
		{"start:a", "Discord", CategoryChat},
		{"start:Microsoft.Office.WINWORD.EXE.15", "Word", CategoryStudy},
		{"start:b", "Word Bulmaca", ""},
		{"start:c", "3ds Max", ""},
		{"start:d", "Bluebear", ""},
		{"file:google|chrome", "Google Chrome", ""},
	} {
		if got := guessCategory(App{Keys: []string{c.key}, Name: c.name}); got != c.want {
			t.Errorf("%s %s: %q, beklenen %q", c.key, c.name, got, c.want)
		}
	}
}

func TestCategoryLimit(t *testing.T) {
	r := newRig(t)
	ctx := context.Background()
	mine := App{Keys: []string{"steam:1"}, Name: "Bir"}
	other := App{Keys: []string{"file:iki", "start:iki"}, Name: "İki"}
	web := App{Keys: []string{"file:google|chrome"}, Name: "Chrome"}
	if err := r.Save(ctx, kid, "cat:yok", 30, ActionLock); !errors.Is(err, ErrNoApp) {
		t.Fatalf("bilinmeyen kategori: %v", err)
	}
	if err := r.Save(ctx, kid, "cat:game", 30, ActionLock); err != nil {
		t.Fatal(err)
	}
	r.act.App = &mine
	r.run(10 * time.Minute)
	r.act.App = &other
	r.run(10 * time.Minute)
	rule := func() RuleState {
		t.Helper()
		x := r.of(kid).Rules
		if len(x) != 1 || x[0].Category() != CategoryGame || x[0].App.Name != "Oyunlar" {
			t.Fatalf("kural %+v", x)
		}
		return x[0]
	}
	near := func(what string, got, want time.Duration) {
		t.Helper()
		if d := (got - want).Abs(); d > 2*tickEvery {
			t.Errorf("%s: %v, beklenen %v", what, got, want)
		}
	}
	near("yalnız tanınan oyun", rule().Used, 10*time.Minute)
	if err := r.SetCategory(ctx, "file:iki", CategoryGame); err != nil {
		t.Fatal(err)
	}
	near("elle eklenince geçmişi de sayılır", rule().Used, 20*time.Minute)
	r.open()
	near("yeniden başlayınca", rule().Used, 20*time.Minute)
	for _, u := range r.of(kid).Apps { // süre uygulamanın kendinde kalır
		if u.ID != "steam:1" && u.ID != "file:iki" || u.Category != CategoryGame {
			t.Errorf("kullanım %+v", u)
		}
	}
	r.act.App = &web
	r.run(20 * time.Minute)
	near("kategorisiz sayılmaz", rule().Used, 20*time.Minute)
	if r.locks != 0 {
		t.Fatal("kategorisiz uygulamada kilitlendi")
	}
	r.act.App = &mine
	r.run(12*time.Minute + Grace)
	if r.locks == 0 {
		t.Error("ortak süre dolunca kilitlenmedi")
	}
	// "Hiçbiri" tahmini geçersiz kılar, boş geri getirir.
	if err := r.SetCategory(ctx, "steam:1", CategoryNone); err != nil {
		t.Fatal(err)
	}
	near("hiçbiri", rule().Used, 10*time.Minute)
	if err := r.SetCategory(ctx, "steam:1", ""); err != nil {
		t.Fatal(err)
	}
	if n := len(r.Categorized()); n != 1 {
		t.Errorf("elle seçilen %d", n)
	}
	if err := r.SetCategory(ctx, "steam:1", "yok"); !errors.Is(err, ErrInvalid) {
		t.Errorf("geçersiz kategori: %v", err)
	}
	// Kategori izinli ya da engelli listeye konmaz.
	if err := r.SetAppRule(ctx, kid, "cat:game", AppBlocked); !errors.Is(err, ErrNoApp) {
		t.Errorf("engel: %v", err)
	}
}
