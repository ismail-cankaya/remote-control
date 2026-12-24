package balance

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"
	"time"
)

// Özellikler rastgele sırayla birlikte kullanılır. Ne olursa olsun: kararan ekranı ebeveyn şifresi
// açar, bekleyen hiçbir şey yeniden başlayınca kaybolmaz. Üç bilgisayar denenir: ebeveyn şifresi
// konmuş, konmamış ve tek hesaplı. Şifre konmamışsa ortak olmayan hesapta kutu yoktur; orada sınırsız
// başka bir yönetici hesabı bulunur.
func TestRandomCombinations(t *testing.T) {
	for seed := range uint64(12) {
		t.Run(fmt.Sprint(seed), func(t *testing.T) { randomRun(t, seed) })
	}
}

func randomRun(t *testing.T, seed uint64) {
	rnd := rand.New(rand.NewPCG(seed, 1))
	pick := func(n int) int { return rnd.IntN(n) }
	r := newRig(t)
	withPasswords(t, r, false)
	password, want := "aile1234", PasswordParent
	account, single := `PC\anne`, seed%3 == 2
	alone := func() {
		if !single {
			return
		}
		account = `PC\cocuk`
		r.o.Accounts = func() ([]Account, error) { return []Account{{SID: kid, Name: account, Admin: true}}, nil }
		r.o.Windows = func(name, p string) (string, error) {
			if name == account && p == winPassword {
				return kid, nil
			}
			return "", errors.New("yanlış")
		}
	}
	if alone(); seed%3 == 0 {
		r.set(password)
		account = ""
	} else {
		password, want = winPassword, PasswordWindows
	}
	ctx := context.Background()
	apps := []App{toy, study, surf, craft, {Keys: []string{"start:pwa", "file:tarayici"}, Name: "YouTube"}}
	r.listed = map[string]App{}
	for _, a := range apps {
		r.listed[a.Keys[0]] = a
	}
	kidA, err := r.SaveKid("", "Ali", "5-7")
	if err != nil {
		t.Fatal(err)
	}
	who := []string{kid, kidA}
	var log []string
	do := func(name string, err error) { log = append(log, fmt.Sprintf("%s: %v", name, err)) }
	windows := func() []Window {
		return []Window{{Days: Days(1 + pick(127)), From: pick(24) * 60, To: pick(24)*60 + 30}}
	}
	for step := range 120 {
		sid := who[pick(2)]
		app := apps[pick(len(apps))].Keys[0]
		if pick(3) == 0 {
			app = "cat:" + Categories[pick(4)]
		}
		action := []string{ActionWarn, ActionDim, ActionDim, ActionLock, ActionSleep}[pick(5)]
		on := pick(2) == 0
		switch pick(24) {
		case 0:
			do("sınır "+sid, r.Save(ctx, sid, "", 1+pick(60), action))
		case 1:
			do("uygulama sınırı "+sid+app, r.Save(ctx, sid, app, 1+pick(30), action))
		case 2:
			do("saat "+sid, r.SaveHours(sid, windows(), action))
		case 3:
			do("ödev "+sid, r.SetHomework(sid, windows()))
		case 4:
			do("mola "+sid, r.SetBreaks(sid, Breaks{Eyes: on, Every: 15 + pick(30), Length: 1 + pick(10), Force: pick(2) == 0}))
		case 5:
			do("kapı "+sid, r.SetGate(ctx, sid, []string{GateOpen, GateAllow, GateApprove}[pick(3)]))
		case 6:
			do("liste "+sid+app, r.SetAppRule(ctx, sid, app, []string{"", AppAllowed, AppBlocked}[pick(3)]))
		case 7:
			do(fmt.Sprint("ortak ", on), r.Share("tel", kid, on, account, password))
		case 8:
			do("profil", r.SetProfile(kid, []string{"", kidA}[pick(2)]))
		case 9:
			do("çocuk", r.SetChildOnly(kid, on))
		case 10:
			do("çocuk kullanıyor", r.SetChild("", on, "", true))
		case 11:
			do("ara "+sid, r.Pause(sid, on))
		case 12:
			do("süre ver "+sid, r.Give(sid, 0, 15))
		case 13:
			do("görev "+sid, r.SaveTask(sid, Task{Name: "Kitap", Minutes: 10 + pick(20), Daily: on}))
		case 14, 15:
			for _, x := range r.of(sid).Tasks {
				do("bitti", r.FinishTask(x.ID))
				if on {
					do("yanıt", r.AnswerTask(sid, x.ID, pick(2) == 0))
				}
			}
		case 16:
			do("kategori "+app, r.SetCategory(ctx, app, append([]string{"", CategoryNone}, Categories...)[pick(6)]))
		case 17:
			do("istisna "+sid+app, r.SetExempt(ctx, sid, app, on))
		case 18:
			for _, x := range r.of(sid).Rules {
				do("bugünlük", r.Skip(sid, x.ID, on))
			}
		case 19:
			if l := r.of(sid).Rules; len(l) > 0 {
				do("kaldır", r.Remove(sid, l[pick(len(l))].ID))
			}
		case 20:
			r.setLocked(1, true)
			r.run(tickEvery)
			r.setLocked(1, false)
		case 21: // uyku
			d := time.Duration(pick(600)) * time.Minute
			r.wall, r.up = r.wall.Add(d), r.up+d
		case 22:
			r.helper = !r.helper
		case 23:
			r.shadeAsk = true
		}
		r.front(apps[pick(len(apps))])
		r.run(time.Duration(1+pick(8)) * time.Minute)
		r.shadeAsk = false
		if len(r.sessions) == 0 { // oturum ayrıldı ya da kilitlendi: yeniden giriş
			r.sessions = []Session{{ID: 1, SID: kid, Name: `PC\cocuk`}}
		}
		r.setLocked(1, false)
		r.run(tickEvery)
		r.unlocked()

		if r.shade != nil && pick(3) == 0 {
			// Üst üste birkaç neden olabilir; her biri şifreyle kalkar, sonunda ekran açılır.
			for range 6 {
				if r.shade == nil {
					break
				}
				if r.shade.Password == "" && want == PasswordWindows && !r.of(kid).Shared {
					if single {
						t.Fatalf("%d. adım: tek hesap ortak değilken karardı %+v\n%v", step, r.shade, log)
					}
					r.shade = nil // kutu yok: başka yönetici hesabı ya da telefon açar
					break
				}
				if r.shade.Password != want {
					t.Fatalf("%d. adım: şifre sorulmuyor %+v\n%v", step, r.shade, log)
				}
				r.input(ShadeInput{Password: password}, PadChoose)
				r.input(ShadeInput{Choice: []string{ChoiceFree, ChoiceHalfHour}[pick(2)]}, PadDone)
				r.run(tickEvery)
				r.unlocked()
			}
			if r.shade != nil {
				t.Fatalf("%d. adım: ekran şifreyle açılmadı %+v\n%v", step, r.shade, log)
			}
		}
		if pick(6) == 0 {
			before := r.saved()
			r.mu.Lock()
			r.flushAll()
			r.mu.Unlock()
			r.shade = nil // süreç hizmetle birlikte kapanır
			r.open()
			withPasswords(t, r, false)
			alone()
			if after := r.saved(); before != after {
				t.Fatalf("%d. adım: yeniden başlayınca değişti\n%s\n%s\n%v", step, before, after, log)
			}
			r.run(tickEvery)
			r.setLocked(1, false)
		}
	}
}

// unlocked, kilit sınırı da dolduğu için kilitlenmiş ekranı açar.
func (r *rig) unlocked() {
	r.setLocked(1, false)
	r.mu.Lock()
	defer r.mu.Unlock()
	if l := r.live[1]; l != nil {
		l.locked = false
	}
}

// saved, diskte durması gerekenlerdir.
func (r *rig) saved() string {
	r.t.Helper()
	list, err := r.State()
	if err != nil {
		r.t.Fatal(err)
	}
	out := map[string]any{"categories": append([]Categorized{}, r.Categorized()...)}
	for _, a := range list {
		var rules []any
		for _, x := range append(slices.Clone(a.Rules), deref(a.Hours)...) {
			ask := Ask{}
			if x.Ask != nil {
				ask = Ask{ID: x.Ask.ID, State: x.Ask.State, Minutes: x.Ask.Minutes}
			}
			rules = append(rules, x.ID, x.App.Keys, x.App.Name, x.Minutes, x.Action, x.Skipped, x.Extra.Milliseconds(), x.Hours, x.DayMinutes, x.Off, ask, x.Used.Truncate(time.Second))
		}
		var wants []any
		for _, q := range a.Wants {
			wants = append(wants, q.ID, q.Keys, q.Name)
		}
		var exempt, gated []any
		for _, x := range a.Exempt {
			exempt = append(exempt, x.Keys, x.Name)
		}
		for _, x := range a.Gated {
			gated = append(gated, x.Keys, x.Name, x.Rule)
		}
		out[a.SID] = []any{a.Name, a.Day, a.Used.Truncate(time.Second), a.Zone, rules, exempt, a.Shared, a.Child, a.Kid, a.Age, a.Profile, a.Paused, a.Gate, gated, a.Homework.Windows, a.Homework.Skipped, a.Breaks, wants, a.Tasks, a.Limited}
	}
	b, err := json.Marshal(out)
	if err != nil {
		r.t.Fatal(err)
	}
	return string(b)
}

func deref(x *RuleState) []RuleState {
	if x == nil {
		return nil
	}
	return []RuleState{*x}
}
