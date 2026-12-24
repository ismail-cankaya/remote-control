// Package balance, kullanım süresini sayar ve sınırları uygular (dijital denge, ADR-0068).
// Süreyi hizmet sayar; oturum yardımcısı yalnız dokunulma ve ses bilgisini verir. Yardımcı yanıt
// vermiyorsa oturum etkin sayılır: onu kapatmak sayacı durdurmaz.
package balance

import (
	"errors"
	"slices"
	"time"
)

// Sınır dolunca yapılan eylemler.
const (
	ActionWarn  = "warn"
	ActionLock  = "lock"
	ActionDim   = "dim"   // ekran karartılır
	ActionSleep = "sleep" // bilgisayar uyur
)

const (
	// MaxMinutes bir günlük sınırın en büyüğüdür.
	MaxMinutes = 24 * 60
	// maxRules bir hesaptaki kural sayısıdır.
	maxRules = 50
	// Grace: eylemden en az bu kadar önce uyarı görünür; kilit açılınca yeniden başlar.
	Grace = time.Minute
	// earlyWarning: bu kadar kala ilk uyarı.
	earlyWarning = 10 * time.Minute
)

var (
	ErrInvalid = errors.New("balance: geçersiz kural")
	ErrUnknown = errors.New("balance: hesap ya da kural yok")
	// ErrNoApp: uygulama tanınmıyor ya da ona bakacak oturum yok.
	ErrNoApp   = errors.New("balance: uygulama bulunamadı")
	ErrTooMany = errors.New("balance: çok fazla kural")
	// ErrAnswered: ek süre isteği yanıtlanmış ya da günü geçmiş.
	ErrAnswered = errors.New("balance: istek yanıtlanmış")
	// ErrTooSoon: son yanıttan sonra yeni istek için erken.
	ErrTooSoon = errors.New("balance: yeni istek için erken")
	// ErrNoOtherAdmin: sınır konursa Yönetici Modu'nu açabilecek hesap kalmaz; hesap ortak
	// yapılırsa konabilir (ADR-0070).
	ErrNoOtherAdmin = errors.New("balance: sınırsız başka yönetici hesabı yok")
)

// App, bir uygulamanın kimliğidir. Keys[0] sürenin yazıldığı addır; ötekiler aynı uygulamanın
// başka yollardan tanınan adlarıdır (ör. Başlat menüsü kaydı ve dosyanın sürüm bilgisi).
type App struct {
	Keys []string `json:"keys"`
	Name string   `json:"name"`
	// System: Windows'un ya da bu programın kendi dosyası; yalnız öndeki uygulamada dolar.
	System bool `json:"system,omitempty"`
	// Category yalnız öndeki uygulamada, kullanım listesinde ve kategori sınırında dolar.
	Category string `json:"-"`
}

func (a App) valid() bool {
	return len(a.Keys) > 0 && !slices.Contains(a.Keys, "") && a.Name != ""
}

// Rule, bir Windows hesabının günlük süre sınırıdır.
type Rule struct {
	ID int64 `json:"id"`
	// App boşsa sınır bilgisayarın tamamınadır.
	App     App    `json:"-"`
	Minutes int    `json:"minutes"`
	Action  string `json:"action"`
	// SkipDay: "Bugün uygulama" denen gün; başka günde etkisizdir.
	SkipDay string `json:"-"`
	// Extra, yalnız ExtraDay gününde sınıra eklenen süredir.
	Extra    time.Duration `json:"-"`
	ExtraDay string        `json:"-"`
	// Hours doluysa kural günlük sınır değil, bilgisayarın kullanım saatleridir; Minutes boştur.
	Hours []Window `json:"-"`
	// ExtraUntil: kullanım saatinde verilen ek sürenin sonu.
	ExtraUntil time.Time `json:"-"`
	// OffDays, günlük sınırın uygulanmadığı günlerdir.
	OffDays Days `json:"-"`
	// DayMinutes, pazartesiden başlayarak o günün sınırıdır; 0 ise Minutes geçer.
	DayMinutes DayMinutes `json:"-"`

	cal calendar // tatiller; judge ve grant doldurur
}

// DayMinutes haftanın günlerinin dakikasıdır; ilki pazartesi.
type DayMinutes [7]int

func (d DayMinutes) valid() bool {
	return !slices.ContainsFunc(d[:], func(m int) bool { return m < 0 || m > MaxMinutes })
}

// hours: kural kullanım saatleridir.
func (r Rule) hours() bool { return len(r.Hours) > 0 }

// whole: sınır bilgisayarın tamamına.
func (r Rule) whole() bool { return len(r.App.Keys) == 0 }

// matches: kural bu uygulamayı kapsıyor.
func (r Rule) matches(a *App) bool {
	if c := r.Category(); c != "" {
		return a != nil && a.Category == c
	}
	return a != nil && slices.ContainsFunc(a.Keys, func(k string) bool { return slices.Contains(r.App.Keys, k) })
}

func (r Rule) valid() bool {
	if r.hours() {
		return r.whole() && len(r.Hours) <= maxWindows && !slices.ContainsFunc(r.Hours, func(w Window) bool { return !w.valid() }) &&
			actionRank(r.Action) >= 0
	}
	return (r.whole() || r.App.valid()) && r.Minutes >= 1 && r.Minutes <= MaxMinutes &&
		actionRank(r.Action) >= 0 && r.OffDays < 1<<7 && r.DayMinutes.valid()
}

// MinutesOn, ek süresiz o günün sınırıdır (dakika).
func (r Rule) MinutesOn(day string) int {
	if t, err := time.Parse(dayFormat, day); err == nil {
		if m := r.DayMinutes[r.cal.weekday(t)]; m > 0 {
			return m
		}
	}
	return r.Minutes
}

// allowed, o gün verilen süredir.
func (r Rule) allowed(day string) time.Duration {
	d := time.Duration(r.MinutesOn(day)) * time.Minute
	if r.ExtraDay != "" && r.ExtraDay == day {
		d += r.Extra
	}
	return d
}

// Verdict, kuralın o andaki sonucudur.
type Verdict struct {
	Skipped   bool
	Remaining time.Duration // en az 0
	Over      bool
	Off       bool // bugün kuralın uygulanmadığı gün
	Today     int  // bugünün sınırı (dakika), ek süresiz; kullanım saatinde 0
	// Yalnız kullanım saatinde: Until hesabın dilimindeki saatle bitiş, Over ise yeniden başlama;
	// Endless: önümüzdeki günlerde bitiş yok.
	Until   time.Time
	Endless bool
	// FreeDay: seçilmemiş gün ve bitişe daha uyarı süresinden çok var.
	FreeDay bool
}

// Evaluate kuralı o günkü kullanıma uygular; saat okumaz.
func Evaluate(r Rule, day string, used time.Duration) Verdict {
	left, m := max(r.allowed(day)-used, 0), r.MinutesOn(day)
	if r.SkipDay != "" && r.SkipDay == day {
		return Verdict{Skipped: true, Remaining: left, Today: m}
	}
	if d, err := time.Parse(dayFormat, day); err == nil && r.cal.has(r.OffDays, d) {
		return Verdict{Off: true, Remaining: left, Today: m}
	}
	return Verdict{Remaining: left, Over: left == 0, Today: m}
}
