package balance

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/lang"
)

// Kullanım saatleri ve istisnalar (5.4, ADR-0068). Öncelik: istisna, kullanım saati, günlük sınır.

const (
	// hoursKey, kullanım saati kuralının tablodaki adıdır; uygulama adları "tür:ad" biçimindedir.
	hoursKey   = "@hours"
	maxWindows = 20
	dayMinutes = 24 * 60
	// horizon'dan sonra da serbestse kullanım saatinin sonu yoktur.
	horizon = 8 * 24 * time.Hour
)

// ErrWeakApp: uygulama yalnız dosya adından tanınıyor; adı değiştirilen her program istisna olurdu.
var ErrWeakApp = errors.New("balance: uygulama güvenle tanınmıyor")

// Days haftanın günleridir; 0. bit pazartesi.
type Days uint8

// DaysOf 1 (pazartesi) – 7 (pazar) sayılarını çevirir.
func DaysOf(list []int) (Days, bool) {
	var d Days
	for _, n := range list {
		if n < 1 || n > 7 {
			return 0, false
		}
		d |= 1 << (n - 1)
	}
	return d, true
}

func (d Days) List() []int {
	out := []int{}
	for n := 1; n <= 7; n++ {
		if d&(1<<(n-1)) != 0 {
			out = append(out, n)
		}
	}
	return out
}

func (d Days) has(t time.Time) bool { return calendar(nil).has(d, t) }

// Window, seçilen günlerde kullanımın serbest olduğu saatlerdir (gün içindeki dakika). To From'dan
// büyük değilse ertesi güne geçer; başladığı günün saatidir.
type Window struct {
	Days Days `json:"days"`
	From int  `json:"from"`
	To   int  `json:"to"`
}

func (w Window) valid() bool {
	return w.Days > 0 && w.Days < 1<<7 && w.From >= 0 && w.From < dayMinutes && w.To >= 0 && w.To < dayMinutes && w.From != w.To
}

func minuteOf(t time.Time) int { return t.Hour()*60 + t.Minute() }

// open: t anında kullanım serbest. Hiçbir dilimde seçilmemiş gün serbesttir.
func (r Rule) open(t time.Time) bool {
	in, chosen := r.inside(t)
	return in || !chosen
}

// inside: t, saatlerden birinin içinde; chosen: t'nin günü seçilmiş.
func (r Rule) inside(t time.Time) (in, chosen bool) {
	m, before := minuteOf(t), t.AddDate(0, 0, -1)
	for _, w := range r.Hours {
		today := r.cal.has(w.Days, t)
		chosen = chosen || today
		if w.From < w.To {
			in = in || today && m >= w.From && m < w.To
		} else {
			in = in || today && m >= w.From || r.cal.has(w.Days, before) && m < w.To
		}
	}
	return in, chosen
}

// edge, t'den sonra durumun değişebileceği ilk andır.
func (r Rule) edge(t time.Time) time.Time {
	day := time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC)
	next := day.AddDate(0, 0, 1)
	for _, w := range r.Hours {
		for _, m := range []int{w.From, w.To} {
			if x := day.Add(time.Duration(m) * time.Minute); x.After(t) && x.Before(next) {
				next = x
			}
		}
	}
	return next
}

// EvaluateHours kullanım saati kuralını uygular. now ve extra hesabın dilimindeki saattir; extra'ya
// kadar ek süre verilmiştir.
func EvaluateHours(r Rule, day string, now, extra time.Time) Verdict {
	v, t := Verdict{Skipped: r.SkipDay != "" && r.SkipDay == day}, now
	for t.Sub(now) < horizon {
		if r.open(t) {
			t = r.edge(t)
		} else if t.Before(extra) {
			t = extra
		} else {
			break
		}
	}
	v.Remaining, v.Until = t.Sub(now), t
	v.FreeDay = v.Remaining > earlyWarning && !slices.ContainsFunc(r.Hours, func(w Window) bool {
		return r.cal.has(w.Days, now) || w.To < w.From && r.cal.has(w.Days, now.AddDate(0, 0, -1)) && minuteOf(now) < w.To
	})
	if v.Remaining >= horizon {
		v.Endless, v.Until = true, time.Time{}
	}
	if v.Remaining == 0 {
		v.Over = !v.Skipped
		for !r.open(t) && t.Sub(now) < horizon {
			t = r.edge(t)
		}
		v.Until = t
	}
	return v
}

// judge kuralı wall anında uygular. e.mu altında çağrılır.
func (e *Engine) judge(a *account, r Rule, wall time.Time) Verdict {
	r.cal = e.holidays
	if !r.hours() {
		return Evaluate(r, a.day, e.usedFor(a, r))
	}
	now := e.local(a, wall)
	return EvaluateHours(r, a.day, now, now.Add(r.ExtraUntil.Sub(wall)))
}

// extend kullanım saatini d kadar uzatır ve eklenen süreyi döner. Ek süre, eklendiği günün
// sonunu aşmaz.
func (e *Engine) extend(a *account, r *Rule, wall time.Time, d time.Duration) time.Duration {
	v, now := e.judge(a, *r, wall), e.local(a, wall)
	base := now
	if !v.Over && !v.Endless {
		base = now.Add(v.Remaining)
	}
	midnight := time.Date(base.Year(), base.Month(), base.Day()+1, 0, 0, 0, 0, time.UTC)
	d = min(d, midnight.Sub(base))
	r.ExtraUntil = wall.Add(base.Add(d).Sub(now))
	return d
}

// ordered, kuralların öncelik sırasıdır: kullanım saati, bilgisayarın sınırı, uygulamalar.
func (a *account) ordered() []Rule {
	class := func(r Rule) int {
		switch {
		case r.hours():
			return 0
		case r.whole():
			return 1
		}
		return 2
	}
	out := slices.Clone(a.rules)
	slices.SortStableFunc(out, func(x, y Rule) int { return class(x) - class(y) })
	return out
}

// exemptApp öndeki uygulamanın istisnasıdır; yoksa nil. İstisnanın yalnız asıl adına bakılır:
// tarayıcıdan kurulan bir uygulamanın istisnası tarayıcıyı kapsamaz.
func (a *account) exemptApp(front *App) *App {
	if front == nil {
		return nil
	}
	for _, x := range a.exempt {
		if slices.Contains(front.Keys, x.Keys[0]) {
			return &x // kopya: istisna silinince bozulmasın
		}
	}
	return nil
}

// Şu an geçerli olanın nedeni.
const (
	NowNone     = "none"     // sınır yok
	NowExempt   = "exempt"   // öndeki uygulama sınıra sayılmıyor
	NowDayOff   = "dayOff"   // kural bu gün uygulanmıyor
	NowSkipped  = "skipped"  // "Bugün uygulama" dendi
	NowHours    = "hours"    // kullanım saati
	NowBlocked  = "blocked"  // öndeki uygulama hesapta kapalı
	NowHomework = "homework" // ödev saati; öndeki uygulama ders değil
	NowBreak    = "rest"     // zorunlu mola
	NowPaused   = "paused"   // telefondan ara verildi
	NowParent   = "parent"   // ekrandan "Ben kullanıyorum" dendi: süre sayılmıyor
	NowLimit    = "limit"    // günlük sınır; App doluysa uygulamanınki
)

// Now, şu an geçerli kuraldır. Dolmuş kural varsa eylemi uygulanan odur; yoksa ilk dolacak olan.
type Now struct {
	Reason string
	Rule   int64  // 0: yok
	App    string // NowExempt ve uygulama sınırında
	Verdict
}

func actionRank(a string) int {
	return slices.Index([]string{ActionWarn, ActionDim, ActionSleep, ActionLock}, a)
}

// decide öncelik sırasındaki kurallardan geçerli olanı seçer. Birden çok kural dolmuşsa eylemi en
// ağır olan, eşitlikte öncelikli olan geçerlidir: count da onu uygular.
func decide(rules []RuleState, exempt *App) Now {
	if exempt != nil {
		return Now{Reason: NowExempt, App: exempt.Name}
	}
	best, off, skipped := -1, false, false
	for i, r := range rules {
		off, skipped = off || r.Off || r.FreeDay, skipped || r.Skipped
		if r.Off || r.Skipped || r.FreeDay {
			continue
		}
		if best < 0 {
			best = i
			continue
		}
		b := rules[best]
		switch {
		case r.Over && (!b.Over || actionRank(r.Action) > actionRank(b.Action)),
			!r.Over && !b.Over && r.Remaining < b.Remaining:
			best = i
		}
	}
	switch {
	case best >= 0 && rules[best].Endless:
		return Now{Reason: NowNone}
	case best >= 0:
		r := rules[best]
		n := Now{Reason: NowLimit, Rule: r.ID, App: r.App.Name, Verdict: r.Verdict}
		if r.hours() {
			n.Reason = NowHours
		}
		return n
	case skipped:
		return Now{Reason: NowSkipped}
	case off:
		return Now{Reason: NowDayOff}
	}
	return Now{Reason: NowNone}
}

// openText saatin yeniden açılacağı andır: "09:00", "yarın 09:00", "pazartesi 09:00".
func openText(now, at time.Time) string {
	days := [...]string{lang.T("pazar", "Sunday"), lang.T("pazartesi", "Monday"), lang.T("salı", "Tuesday"), lang.T("çarşamba", "Wednesday"),
		lang.T("perşembe", "Thursday"), lang.T("cuma", "Friday"), lang.T("cumartesi", "Saturday")}
	switch at.Format(dayFormat) {
	case now.Format(dayFormat):
		return at.Format("15:04")
	case now.AddDate(0, 0, 1).Format(dayFormat):
		return lang.T("yarın ", "tomorrow ") + at.Format("15:04")
	}
	return days[at.Weekday()] + " " + at.Format("15:04")
}

// SaveHours hesabın kullanım saatlerini koyar ya da değiştirir; bilgisayarın tamamınadır.
func (e *Engine) SaveHours(sid string, windows []Window, action string) error {
	return e.saveRule(sid, Rule{Hours: slices.Clone(windows), Action: action}, LimitDays{})
}

// SetExempt uygulamayı sınıra sayılmayanlara ekler ya da çıkarır.
func (e *Engine) SetExempt(ctx context.Context, sid, id string, on bool) error {
	var app App
	if on {
		x, err := e.resolve(ctx, sid, id)
		if err != nil {
			return err
		}
		if !x.valid() || strings.HasPrefix(x.Keys[0], "exe:") {
			return ErrWeakApp
		}
		app = x
	}
	list, err := e.o.Accounts()
	if err != nil {
		return err
	}
	e.mu.Lock()
	err = func() error {
		a := e.accounts[sid]
		if a == nil {
			i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid })
			if i < 0 {
				return ErrUnknown
			}
			a = newAccount(sid, list[i].Name)
			e.roll(a, e.o.Now().Round(0))
		}
		if !on {
			if err := e.s.removeExempt(sid, id); err != nil {
				return err
			}
			a.exempt = slices.DeleteFunc(a.exempt, func(x App) bool { return x.Keys[0] == id })
			return nil
		}
		if a.exemptApp(&App{Keys: app.Keys[:1]}) != nil {
			return nil
		}
		if len(a.exempt) >= maxRules {
			return ErrTooMany
		}
		if err := e.s.addExempt(a, app); err != nil {
			return err
		}
		a.exempt = append(a.exempt, app)
		e.accounts[sid] = a
		return nil
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (s store) addExempt(a *account, x App) error {
	if err := s.saveAccount(a); err != nil {
		return err
	}
	_, err := s.db.Exec(`INSERT INTO balance_exempt (sid, app, name, keys) VALUES (?, ?, ?, ?)`, a.sid, x.Keys[0], x.Name, encodeKeys(x.Keys))
	return err
}

func (s store) removeExempt(sid, app string) error {
	_, err := s.db.Exec(`DELETE FROM balance_exempt WHERE sid = ? AND app = ?`, sid, app)
	return err
}

func (s store) loadExempt(accounts map[string]*account) error {
	rows, err := s.db.Query(`SELECT sid, app, name, keys FROM balance_exempt ORDER BY rowid`)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var sid, app, name, keys string
		if err := rows.Scan(&sid, &app, &name, &keys); err != nil {
			return err
		}
		if a := accounts[sid]; a != nil {
			a.exempt = append(a.exempt, App{Keys: decodeKeys(app, keys), Name: name})
		}
	}
	return rows.Err()
}

func encodeHours(w []Window) string {
	if len(w) == 0 {
		return ""
	}
	b, _ := json.Marshal(w)
	return string(b)
}

func decodeHours(raw string) ([]Window, error) {
	var w []Window
	if err := json.Unmarshal([]byte(raw), &w); err != nil {
		return nil, fmt.Errorf("kullanım saatleri okunamadı: %w", err)
	}
	return w, nil
}
