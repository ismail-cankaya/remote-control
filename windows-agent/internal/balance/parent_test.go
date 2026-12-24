package balance

import (
	"context"
	"errors"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
)

const winPassword = "windows-parolasi"

// withPasswords sahte bilgisayara Windows parolalarını ve deneme sayacını bağlar.
func withPasswords(t *testing.T, r *rig, blank bool) {
	t.Helper()
	m, err := authz.NewManager(authz.Options{DB: r.db})
	if err != nil {
		t.Fatal(err)
	}
	r.o.Try, r.rounds = m.Try, 2
	r.o.Windows = func(account, password string) (string, error) {
		switch {
		case blank && password == "":
			return "", authz.ErrBlank
		case blank || password != winPassword:
			return "", errors.New("yanlış")
		case account == `PC\anne`:
			return parent, nil
		}
		return "", authz.ErrNotAdmin
	}
}

// onScreen ekranı kullanan hesabı değiştirir.
func (r *rig) onScreen(sid string) {
	r.sessions = []Session{{ID: 1, SID: sid, Name: `PC\anne`}}
	r.tick(context.Background())
}

func (r *rig) input(in ShadeInput, want string) ShadeReply {
	r.t.Helper()
	got := r.padInput(1, in)
	if got.State != want {
		r.t.Fatalf("%+v → %+v, beklenen %q", in, got, want)
	}
	return got
}

func (r *rig) set(password string) {
	r.t.Helper()
	c := ParentChange{New: &password, Account: `PC\anne`, Password: winPassword}
	if _, err := r.SetParent("telefon", c); err != nil {
		r.t.Fatal(err)
	}
}

func (r *rig) kinds(kind string) (n int) {
	r.eventMu.Lock()
	defer r.eventMu.Unlock()
	for _, x := range r.events {
		if x.Kind == kind {
			n++
		}
	}
	return n
}

func TestSharedAccountLimit(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.onScreen(parent)
	save := func(action string) error { return r.Save(context.Background(), parent, "", 5, action) }
	if err := save(ActionDim); !errors.Is(err, ErrNoOtherAdmin) {
		t.Fatalf("tek yönetici: %v", err)
	}
	var bad *authz.BadPasswordError
	if err := r.Share("telefon", parent, true, `PC\anne`, "x"); !errors.As(err, &bad) || r.Shared(parent) {
		t.Fatalf("yanlış parola: %v", err)
	}
	if err := r.Share("telefon", parent, true, `PC\anne`, winPassword); err != nil {
		t.Fatal(err)
	}
	if err := save(ActionLock); !errors.Is(err, ErrSharedAction) {
		t.Fatalf("kilit: %v", err)
	}
	if err := save(ActionDim); err != nil {
		t.Fatal(err)
	}
	if !r.CanAdmin(parent) {
		t.Fatal("ortak hesap yönetici sayılmalı")
	}
	if err := r.Share("telefon", parent, false, "", ""); !errors.Is(err, ErrNoOtherAdmin) {
		t.Fatalf("sınır varken ortaklık kalktı: %v", err)
	}
	r.run(7 * time.Minute)
	if r.shade == nil || r.shade.Password != PasswordWindows || r.shade.Account != `PC\anne` {
		t.Fatalf("karartma: %+v", r.shade)
	}
	r.open() // servis yeniden başladı
	if st := r.of(parent); !st.Shared || r.Parent().Account != `PC\anne` {
		t.Fatalf("kayıt: %+v %+v", st, r.Parent())
	}
}

func TestUnlockChoices(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.onScreen(parent)
	if err := r.Share("telefon", parent, true, `PC\anne`, winPassword); err != nil {
		t.Fatal(err)
	}
	if err := r.Save(context.Background(), parent, "", 5, ActionDim); err != nil {
		t.Fatal(err)
	}
	dark := func(want bool) {
		t.Helper()
		r.run(tickEvery)
		if (r.shade != nil) != want {
			t.Fatalf("karartma %+v, beklenen %v", r.shade, want)
		}
	}
	r.run(7 * time.Minute)
	dark(true)

	r.input(ShadeInput{Choice: ChoiceHalfHour}, "") // parolasız seçim geçmez
	dark(true)
	if got := r.input(ShadeInput{Password: "x"}, PadWrong); got.Left != authz.MaxPasswordAttempts-1 {
		t.Fatalf("kalan: %+v", got)
	}
	r.input(ShadeInput{Password: winPassword}, PadChoose)
	r.input(ShadeInput{}, PadKeep)
	r.run(chooseTime)
	r.input(ShadeInput{}, "") // seçim süresi geçti
	r.input(ShadeInput{Choice: ChoiceFree}, "")

	r.input(ShadeInput{Password: winPassword}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHalfHour}, PadDone)
	dark(false)
	r.run(29 * time.Minute)
	dark(false)
	r.run(3 * time.Minute)
	dark(true)

	r.input(ShadeInput{Password: winPassword}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceParent}, PadDone)
	dark(false)
	used := r.of(parent).Used
	r.run(2 * time.Hour)
	r.used(parent, used)
	if st := r.of(parent); st.Now.Reason != NowParent {
		t.Fatalf("şu an: %+v", st.Now)
	}
	r.act.Idle = time.Hour // yerinden kalktı
	r.run(parentIdle - time.Minute)
	dark(false)
	r.act.Idle = 0
	r.run(time.Minute)
	r.setLocked(1, true)
	r.run(tickEvery)
	r.setLocked(1, false)
	r.run(2 * time.Minute)
	dark(true)

	r.input(ShadeInput{Password: winPassword}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceFree}, PadDone)
	r.run(5 * time.Hour)
	dark(false)
	if n := r.kinds(EventUnlock); n != 3 {
		t.Fatalf("açma olayı %d", n)
	}
}

func TestParentUseEndsWhenIdle(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("ebeveyn")
	r.limit(5, ActionDim)
	r.run(7 * time.Minute)
	r.input(ShadeInput{Password: "ebeveyn"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceParent}, PadDone)
	r.helper = false // yardımcı kapatıldı: dokunma bilinmiyor
	r.run(parentIdle - time.Minute)
	if r.shade != nil {
		t.Fatal("erken karardı")
	}
	r.run(3 * time.Minute)
	if r.shade == nil {
		t.Fatal("yardımcıyı kapatmak süreyi serbest bıraktı")
	}
}

func TestScreenLockout(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("ebeveyn")
	r.limit(5, ActionDim)
	r.run(7 * time.Minute)
	if r.shade == nil || r.shade.Password != PasswordParent {
		t.Fatalf("karartma: %+v", r.shade)
	}
	r.input(ShadeInput{Password: winPassword}, PadWrong) // ebeveyn parolası varken yalnız o açar
	for range authz.MaxPasswordAttempts - 2 {
		r.input(ShadeInput{Password: "x"}, PadWrong)
	}
	r.input(ShadeInput{Password: "x"}, PadWait)
	if got := r.input(ShadeInput{Password: "ebeveyn"}, PadWait); got.Seconds <= 0 || got.Seconds > 300 {
		t.Fatalf("bekleme: %+v", got)
	}
	if err := r.Share("telefon", kid, true, "", "ebeveyn"); err != nil {
		t.Fatalf("ekrandaki denemeler telefonu etkiledi: %v", err)
	}
	if r.kinds(EventBadPassword) != authz.MaxPasswordAttempts {
		t.Fatalf("yanlış parola olayı: %+v", r.events)
	}
}

func TestUnlockCoversWholeComputerRules(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("ebeveyn")
	game := App{Keys: []string{"start:oyun"}, Name: "Oyun"}
	r.act.App = &game
	r.run(time.Minute)
	if err := r.Save(context.Background(), kid, game.Keys[0], 4, ActionDim); err != nil {
		t.Fatal(err)
	}
	r.limit(20, ActionDim)
	r.run(6 * time.Minute)
	if r.shade == nil || r.shade.App != "Oyun" {
		t.Fatalf("karartma: %+v", r.shade)
	}
	r.input(ShadeInput{Password: "ebeveyn"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHour}, PadDone)
	r.run(tickEvery)
	if st := r.of(kid); r.shade != nil || st.Rules[0].Extra != 0 { // bilgisayarın tamamı değişmez
		t.Fatalf("uygulama açılınca: %+v %+v", r.shade, st.Rules)
	}
	r.run(16 * time.Minute)
	if r.shade == nil || r.shade.App != "" {
		t.Fatalf("bilgisayarın süresi: %+v", r.shade)
	}
	r.input(ShadeInput{Password: "ebeveyn"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHour}, PadDone)
	r.run(50 * time.Minute)
	if r.shade != nil && r.shade.App == "" {
		t.Fatalf("bir saat dolmadan karardı: %+v", r.shade)
	}
}

func TestParentPassword(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	str := func(s string) *string { return &s }
	change := func(c ParentChange, want error) bool {
		t.Helper()
		reset, err := r.SetParent("telefon", c)
		if want == nil && err != nil || want != nil && !errors.Is(err, want) {
			t.Fatalf("%+v: %v, beklenen %v", c, err, want)
		}
		return reset
	}
	anne := ParentChange{Account: `PC\anne`, Password: winPassword}
	with := func(c ParentChange, password string) ParentChange { c.New = &password; return c }
	change(with(anne, "abc"), ErrInvalid)
	change(ParentChange{New: str("ebeveyn")}, authz.ErrPasswordRequired)
	change(ParentChange{New: str("")}, ErrInvalid)
	if change(with(anne, "ebeveyn"), nil) {
		t.Fatal("ilk koyma sıfırlama sayıldı")
	}
	r.open()
	withPasswords(t, r, false)
	if !r.ParentSet() || r.CheckParent("ebeveyn") != nil || r.CheckParent("Ebeveyn") == nil || r.CheckParent("") == nil {
		t.Fatal("saklanan parola")
	}
	var bad *authz.BadPasswordError
	if _, err := r.SetParent("telefon", ParentChange{New: str("yeni-parola"), Current: "x"}); !errors.As(err, &bad) {
		t.Fatalf("yanlış parola: %v", err)
	}
	change(ParentChange{New: str("yeni-parola"), Current: "ebeveyn"}, nil)
	on := true
	paired := false
	r.o.Paired = func() bool { return paired }
	change(ParentChange{ResetRemote: &on, Current: "yeni-parola"}, ErrNoPhone)
	paired = true
	change(ParentChange{ResetRemote: &on, Current: "yeni-parola"}, nil)
	change(with(anne, "baska-parola"), ErrResetRemote)
	if paired = false; r.Parent().ResetRemote { // telefon kalmadı: bilgisayardan sıfırlanabilir
		t.Fatal("telefon yokken yalnız telefondan")
	}
	paired = true
	remote := with(anne, "baska-parola")
	remote.Remote = true
	if !change(remote, nil) || r.CheckParent("baska-parola") != nil {
		t.Fatal("telefondan sıfırlama")
	}
	change(ParentChange{New: str(""), Current: "baska-parola"}, nil)
	if p := r.Parent(); p.Set || p.ResetRemote {
		t.Fatalf("kaldırılan parola: %+v", p)
	}
}

func TestBlankWindowsPassword(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, true)
	if err := r.Share("telefon", parent, true, `PC\anne`, ""); !errors.Is(err, authz.ErrBlank) {
		t.Fatalf("parolasız hesap: %v", err)
	}
	pw := "ebeveyn"
	c := ParentChange{New: &pw, Account: `PC\anne`}
	if _, err := r.SetParent("telefon", c); !errors.Is(err, authz.ErrBlank) {
		t.Fatalf("yönetici modu kapalıyken: %v", err)
	}
	c.Admin = true
	if _, err := r.SetParent("telefon", c); err != nil {
		t.Fatal(err)
	}
	if err := r.Share("telefon", parent, true, "", pw); err != nil {
		t.Fatal(err)
	}
	none := ""
	if _, err := r.SetParent("telefon", ParentChange{New: &none, Current: pw}); !errors.Is(err, authz.ErrBlank) || !r.ParentSet() {
		t.Fatalf("ekranı kimse açamayacakken parola kalktı: %v", err)
	}
}

func TestSharingTurnsLocksIntoDim(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.limit(30, ActionLock)
	if err := r.Share("telefon", kid, true, `PC\anne`, winPassword); err != nil {
		t.Fatal(err)
	}
	r.open()
	if st := r.of(kid); !st.Shared || st.Rules[0].Action != ActionDim {
		t.Fatalf("%+v", st)
	}
}

func TestPadLoop(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("ebeveyn")
	r.limit(5, ActionDim)
	type step struct {
		reply ShadeReply
		in    ShadeInput
	}
	in, out := make(chan ShadeInput), make(chan ShadeReply, 8)
	r.o.ShadeWait = func(ctx context.Context, _ uint32, reply ShadeReply) (ShadeInput, error) {
		out <- reply
		select {
		case x := <-in:
			return x, nil
		case <-ctx.Done():
			return ShadeInput{}, ctx.Err()
		}
	}
	lost := false
	r.o.ShadeLost = func(uint32) bool { return lost }
	r.run(6*time.Minute + 10*tickEvery)
	for _, x := range []step{{ShadeReply{}, ShadeInput{Password: "x"}}, {ShadeReply{State: PadWrong, Left: 4}, ShadeInput{Password: "ebeveyn"}},
		{ShadeReply{State: PadChoose}, ShadeInput{Choice: ChoiceHour}}} {
		if got := <-out; got != x.reply {
			t.Fatalf("yanıt %+v, beklenen %+v", got, x.reply)
		}
		in <- x.in
	}
	for end := time.Now().Add(5 * time.Second); r.kinds(EventUnlock) == 0 && time.Now().Before(end); time.Sleep(time.Millisecond) {
	}
	lost = true
	r.run(10 * tickEvery)
	if r.shade != nil || r.kinds(EventShadeClosed) != 0 {
		t.Fatalf("açılmadı: %+v", r.events)
	}
	if len(out) != 0 {
		t.Fatal("karartma kalkınca bekleyen kalmamalı")
	}
	r.run(62 * time.Minute)
	if r.kinds(EventShadeClosed) != 1 {
		t.Fatalf("kapatma bir kez bildirilmeli: %d", r.kinds(EventShadeClosed))
	}
}
