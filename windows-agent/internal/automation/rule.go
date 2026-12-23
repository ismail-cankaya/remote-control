// Package automation, bu bilgisayardaki hazır kuralları çalıştırır (ADR-0055): "telefon ağdan
// çıkınca kilitle" gibi. Tetikler ve eylemler sabit listedendir; serbest komut yoktur.
package automation

import (
	"errors"
	"slices"
	"strings"
)

// Tetikler.
const (
	// TriggerLeft: cihaz Minutes dakikadır ağda yok.
	TriggerLeft = "left"
	// TriggerArrived: cihaz ağa geri geldi.
	TriggerArrived = "arrived"
)

// Eylemler.
const (
	ActionLock   = "lock"
	ActionSleep  = "sleep"
	ActionMute   = "mute"
	ActionUnmute = "unmute"
)

// MaxRules kural sayısı sınırıdır.
const MaxRules = 20

// Trigger kuralın koşuludur; türün kullanmadığı alanlar boştur.
type Trigger struct {
	Kind     string `json:"kind"`
	ClientID string `json:"clientId,omitempty"`
	Minutes  int    `json:"minutes,omitempty"`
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
	r.Trigger = t
	return r, nil
}
