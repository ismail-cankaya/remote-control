// Package balance, kullanım süresini sayar ve sınırları uygular (dijital denge, ADR-0068).
// Süreyi hizmet sayar; oturum yardımcısı yalnız dokunulma ve ses bilgisini verir. Yardımcı yanıt
// vermiyorsa oturum etkin sayılır: onu kapatmak sayacı durdurmaz.
package balance

import (
	"errors"
	"time"
)

// Sınır dolunca yapılan eylemler.
const (
	ActionWarn = "warn"
	ActionLock = "lock"
)

const (
	// MaxMinutes bir günlük sınırın en büyüğüdür.
	MaxMinutes = 24 * 60
	// Grace: eylemden en az bu kadar önce uyarı görünür; kilit açılınca yeniden başlar.
	Grace = time.Minute
	// earlyWarning: bu kadar kala ilk uyarı.
	earlyWarning = 10 * time.Minute
)

var (
	ErrInvalid = errors.New("balance: geçersiz kural")
	ErrUnknown = errors.New("balance: hesap ya da kural yok")
	// ErrNoOtherAdmin: sınır konursa Yönetici Modu'nu açabilecek hesap kalmaz.
	ErrNoOtherAdmin = errors.New("balance: sınırsız başka yönetici hesabı yok")
)

// Rule, bir Windows hesabının günlük süre sınırıdır.
type Rule struct {
	ID      int64  `json:"id"`
	Minutes int    `json:"minutes"`
	Action  string `json:"action"`
	// SkipDay: "Bugün uygulama" denen gün; başka günde etkisizdir.
	SkipDay string `json:"-"`
}

func (r Rule) valid() bool {
	return r.Minutes >= 1 && r.Minutes <= MaxMinutes && (r.Action == ActionWarn || r.Action == ActionLock)
}

// Verdict, kuralın o andaki sonucudur.
type Verdict struct {
	Skipped   bool
	Remaining time.Duration // en az 0
	Over      bool
}

// Evaluate kuralı o günkü kullanıma uygular; saat okumaz.
func Evaluate(r Rule, day string, used time.Duration) Verdict {
	left := max(time.Duration(r.Minutes)*time.Minute-used, 0)
	if r.SkipDay != "" && r.SkipDay == day {
		return Verdict{Skipped: true, Remaining: left}
	}
	return Verdict{Remaining: left, Over: left == 0}
}
