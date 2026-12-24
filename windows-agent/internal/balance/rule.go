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
	// ErrNoOtherAdmin: sınır konursa Yönetici Modu'nu açabilecek hesap kalmaz.
	ErrNoOtherAdmin = errors.New("balance: sınırsız başka yönetici hesabı yok")
)

// App, bir uygulamanın kimliğidir. Keys[0] sürenin yazıldığı addır; ötekiler aynı uygulamanın
// başka yollardan tanınan adlarıdır (ör. Başlat menüsü kaydı ve dosyanın sürüm bilgisi).
type App struct {
	Keys []string `json:"keys"`
	Name string   `json:"name"`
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
}

// whole: sınır bilgisayarın tamamına.
func (r Rule) whole() bool { return len(r.App.Keys) == 0 }

// matches: kural bu uygulamayı kapsıyor.
func (r Rule) matches(a *App) bool {
	return a != nil && slices.ContainsFunc(a.Keys, func(k string) bool { return slices.Contains(r.App.Keys, k) })
}

func (r Rule) valid() bool {
	return (r.whole() || r.App.valid()) && r.Minutes >= 1 && r.Minutes <= MaxMinutes &&
		slices.Contains([]string{ActionWarn, ActionLock, ActionDim, ActionSleep}, r.Action)
}

// allowed, o gün verilen süredir.
func (r Rule) allowed(day string) time.Duration {
	d := time.Duration(r.Minutes) * time.Minute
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
}

// Evaluate kuralı o günkü kullanıma uygular; saat okumaz.
func Evaluate(r Rule, day string, used time.Duration) Verdict {
	left := max(r.allowed(day)-used, 0)
	if r.SkipDay != "" && r.SkipDay == day {
		return Verdict{Skipped: true, Remaining: left}
	}
	return Verdict{Remaining: left, Over: left == 0}
}
