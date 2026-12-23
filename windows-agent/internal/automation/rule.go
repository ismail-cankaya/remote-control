// Package automation, bu bilgisayardaki hazır kuralları çalıştırır (ADR-0055): "telefon ağdan
// çıkınca kilitle" gibi. Tetikler ve eylemler sabit listedendir; serbest komut yoktur.
package automation

import (
	"errors"
	"slices"
	"strings"
	"time"
)

// Tetikler.
const (
	// TriggerLeft: cihaz Minutes dakikadır ağda yok.
	TriggerLeft = "left"
	// TriggerArrived: cihaz ağa geri geldi.
	TriggerArrived = "arrived"
	// TriggerTime: seçilen günlerde Time saati geldi (bilgisayarın yerel saati).
	TriggerTime = "time"
	// TriggerBattery: prizde değilken pil Percent yüzdesine indi.
	TriggerBattery = "battery"
)

// Eylemler.
const (
	ActionLock   = "lock"
	ActionSleep  = "sleep"
	ActionMute   = "mute"
	ActionUnmute = "unmute"
	// ActionShutdown iki dakika sonraya kapatma kurar; iptal edilebilir.
	ActionShutdown = "shutdown"
)

// MaxRules kural sayısı sınırıdır.
const MaxRules = 20

// Trigger kuralın koşuludur; türün kullanmadığı alanlar boştur.
type Trigger struct {
	Kind     string `json:"kind"`
	ClientID string `json:"clientId,omitempty"`
	Minutes  int    `json:"minutes,omitempty"`
	Time     string `json:"time,omitempty"` // SS:DD
	Days     []int  `json:"days,omitempty"` // 1 pazartesi … 7 pazar
	Percent  int    `json:"percent,omitempty"`
}

// Rule tek kuraldır.
type Rule struct {
	ID      string  `json:"id"`
	Enabled bool    `json:"enabled"`
	Trigger Trigger `json:"trigger"`
	Action  string  `json:"action"`
}

// ErrInvalid geçersiz kuraldır.
var ErrInvalid = errors.New("geçersiz kural")

// ErrTooMany kural sınırına ulaşıldı.
var ErrTooMany = errors.New("en çok 20 kural eklenebilir")

// actions, tetik başına izinli eylemlerdir.
var actions = map[string][]string{
	TriggerLeft:    {ActionLock, ActionSleep, ActionMute},
	TriggerArrived: {ActionUnmute, ActionMute},
	TriggerTime:    {ActionLock, ActionSleep, ActionShutdown, ActionMute, ActionUnmute},
	TriggerBattery: {ActionSleep, ActionShutdown},
}

// clean kuralı denetler ve kullanılmayan alanları atar.
func (r Rule) clean() (Rule, error) {
	allowed, ok := actions[r.Trigger.Kind]
	if !ok || !slices.Contains(allowed, r.Action) {
		return r, ErrInvalid
	}
	t := Trigger{Kind: r.Trigger.Kind}
	switch t.Kind {
	case TriggerLeft, TriggerArrived:
		t.ClientID = strings.TrimSpace(r.Trigger.ClientID)
		if t.ClientID == "" || len(t.ClientID) > 128 {
			return r, ErrInvalid
		}
		if t.Kind == TriggerLeft {
			t.Minutes = r.Trigger.Minutes
			if t.Minutes < 2 || t.Minutes > 120 {
				return r, ErrInvalid
			}
		}
	}
	switch t.Kind {
	case TriggerTime:
		if _, _, ok := clock(r.Trigger.Time); !ok || len(r.Trigger.Days) == 0 {
			return r, ErrInvalid
		}
		t.Time = r.Trigger.Time
		t.Days = slices.Compact(slices.Sorted(slices.Values(r.Trigger.Days)))
		if t.Days[0] < 1 || t.Days[len(t.Days)-1] > 7 {
			return r, ErrInvalid
		}
	case TriggerBattery:
		t.Percent = r.Trigger.Percent
		if t.Percent < 5 || t.Percent > 50 {
			return r, ErrInvalid
		}
	}
	r.Trigger = t
	return r, nil
}

// clock "SS:DD" metnini çözer.
func clock(s string) (h, m int, ok bool) {
	t, err := time.Parse("15:04", s)
	return t.Hour(), t.Minute(), err == nil && len(s) == 5
}

// due, kuralın saatinin (after, now] aralığına düşüp düşmediğidir. Beş dakikadan eski saat
// kaçırılmış sayılır: bilgisayar uykudan uyanınca gece kuralı çalışmasın.
func (t Trigger) due(after, now time.Time) bool {
	h, m, ok := clock(t.Time)
	if !ok {
		return false
	}
	for _, back := range []int{0, 1} { // gece yarısını aşan yoklama
		y, mo, d := now.Date()
		at := time.Date(y, mo, d-back, h, m, 0, 0, now.Location())
		day := int(at.Weekday())
		if day == 0 {
			day = 7
		}
		if slices.Contains(t.Days, day) && at.After(after) && !at.After(now) && now.Sub(at) < 5*time.Minute {
			return true
		}
	}
	return false
}
