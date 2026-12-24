package server

import (
	"errors"
	"fmt"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/balance"
	"remotecontrol/windows-agent/internal/protocol"
)

// Dijital denge (ADR-0068, protocol/README.md §5.23); iki kanalda aynıdır.

const eventBalance = "balance.changed"

func init() {
	for _, p := range []authz.Policy{remotePolicy, localPolicy} {
		p.Add(authz.Paired, "balance.get")
		p.Add(authz.Admin, "balance.save", "balance.remove", "balance.skip", "balance.align")
	}
}

// BalanceService, süre sayacı ve sınırlarıdır (balance.Engine).
type BalanceService interface {
	State() ([]balance.AccountState, error)
	Save(sid string, minutes int, action string) error
	Remove(sid string, id int64) error
	Skip(sid string, id int64, on bool) error
	Align(sid string) error
}

// ClockAlerts, saat değişikliğini telefonlara bildirir (alerts.Hub).
type ClockAlerts interface{ ClockChanged(forward bool) }

type balanceParams struct {
	SID     string `json:"sid"`
	ID      int64  `json:"id"`
	Minutes int    `json:"minutes"`
	Action  string `json:"action"`
	Skip    *bool  `json:"skip"`
}

// balanceDetail günlüğe yazılacak hesap ve değişikliktir.
func (s *ControlServer) balanceDetail(msg protocol.Message) string {
	var p balanceParams
	if s.d.Balance == nil || !strings.HasPrefix(msg.Method, "balance.") || decodeParams(msg.Params, &p) != nil {
		return ""
	}
	list, err := s.d.Balance.State()
	if err != nil {
		return ""
	}
	for _, a := range list {
		if a.SID != p.SID {
			continue
		}
		switch msg.Method {
		case "balance.save":
			return fmt.Sprintf("%s: %d dk, %s", a.Name, p.Minutes, actionName(p.Action))
		case "balance.skip":
			if p.Skip != nil && !*p.Skip {
				return a.Name + ": yeniden uygula"
			}
			return a.Name + ": bugün uygulama"
		}
		return a.Name
	}
	return ""
}

// actionName eylemin günlükte görünen adıdır.
func actionName(a string) string {
	switch a {
	case balance.ActionWarn:
		return "uyar"
	case balance.ActionLock:
		return "kilitle"
	}
	return a
}

// balance iki kanalın `balance.*` isteklerini işler. by: değişikliği yapan.
func (s *ControlServer) balance(by authz.Subject, msg protocol.Message) (any, *rpcError) {
	b := s.d.Balance
	if b == nil {
		return nil, unavailableReason("Dijital denge bu bilgisayarda kullanılamıyor", "unsupported")
	}
	var p balanceParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	var err error
	switch msg.Method {
	case "balance.get":
	case "balance.save":
		if err = b.Save(p.SID, p.Minutes, p.Action); err == nil && s.d.Authz != nil {
			s.d.Authz.EndUnproven(by.ID)
		}
	case "balance.remove":
		err = b.Remove(p.SID, p.ID)
	case "balance.skip":
		if p.Skip == nil {
			return nil, newErr(protocol.CodeInvalidParams, "skip gerekli")
		}
		err = b.Skip(p.SID, p.ID, *p.Skip)
	case "balance.align":
		err = b.Align(p.SID)
	default:
		return nil, unknownMethod(msg.Method)
	}
	switch {
	case errors.Is(err, balance.ErrInvalid):
		return nil, newErr(protocol.CodeInvalidParams, "minutes 1-1440, action warn ya da lock olmalı")
	case errors.Is(err, balance.ErrUnknown):
		return nil, newErr(protocol.CodeInvalidParams, "hesap ya da sınır bulunamadı")
	case errors.Is(err, balance.ErrNoOtherAdmin):
		return nil, unavailableReason("Bilgisayarda sınırsız başka bir yönetici hesabı olmalı", "no_other_admin")
	case err != nil:
		s.d.Log.Error("süre sınırı işlemi yapılamadı", "method", msg.Method, "err", err)
		return nil, newErr(protocol.CodeInternal, "Süre sınırı işlemi yapılamadı")
	}
	list, err := b.State()
	if err != nil {
		s.d.Log.Error("kullanım okunamadı", "err", err)
		return nil, newErr(protocol.CodeInternal, "Kullanım okunamadı")
	}
	return balanceJSON(list), nil
}

func balanceJSON(list []balance.AccountState) map[string]any {
	accounts := make([]map[string]any, 0, len(list))
	for _, a := range list {
		rules := make([]map[string]any, 0, len(a.Rules))
		for _, r := range a.Rules {
			rules = append(rules, map[string]any{"id": r.ID, "minutes": r.Minutes, "action": r.Action,
				"skipped": r.Skipped, "over": r.Over, "remainingSeconds": int(r.Remaining / time.Second)})
		}
		x := map[string]any{"sid": a.SID, "name": a.Name, "admin": a.Admin, "current": a.Current,
			"day": a.Day, "usedSeconds": int(a.Used / time.Second), "rules": rules}
		if a.Ahead {
			x["clockBehind"] = true
		}
		if a.Zone != "" {
			x["zone"] = a.Zone
		}
		accounts = append(accounts, x)
	}
	return map[string]any{"accounts": accounts}
}

// BalanceChanged değişikliği iki kanala duyurur; alan taraf balance.get ile okur.
func (s *ControlServer) BalanceChanged() {
	s.reg.each(func(c *conn) { go c.sendEvent(eventBalance, struct{}{}) })
	if s.localEvent != nil {
		s.localEvent(eventBalance, struct{}{})
	}
}

// BalanceEvent sayacın olaylarını günlüğe yazar; saat değişikliğini telefonlara da bildirir.
func (s *ControlServer) BalanceEvent(e balance.Event) {
	by := authz.Subject{ID: "system", Name: "Bilgisayar"}
	record := func(action, detail string) {
		if m := s.d.Authz; m != nil && m.Audit() != nil {
			m.Record(by, action, audit.ResultAllowed, detail)
		}
	}
	switch e.Kind {
	case balance.EventReached:
		record("balance.reached", e.Account+", "+actionName(e.Action))
	case balance.EventClock:
		dir := "ileri"
		if e.Jump < 0 {
			dir = "geri"
		}
		record("balance.clock", fmt.Sprintf("%d dk %s", int(e.Jump.Abs().Round(time.Minute)/time.Minute), dir))
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ClockChanged(e.Jump > 0)
		}
	}
}
