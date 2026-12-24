package server

import (
	"context"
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
		p.Add(authz.Paired, "balance.get", "balance.apps")
		p.Add(authz.Admin, "balance.save", "balance.remove", "balance.skip", "balance.align", "balance.answer")
	}
	// Ek süreyi yalnız bilgisayarın başındaki ister; kimin istediği ekrandaki hesaptır.
	localPolicy.Add(authz.Paired, "balance.ask")
}

// BalanceService, süre sayacı ve sınırlarıdır (balance.Engine).
type BalanceService interface {
	State() ([]balance.AccountState, error)
	Save(ctx context.Context, sid, app string, minutes int, action string) error
	Remove(sid string, id int64) error
	Skip(sid string, id int64, on bool) error
	Align(sid string) error
	Ask(sid string, rule int64) error
	Answer(sid string, rule, ask int64, minutes int) error
}

// ClockAlerts, saat değişikliğini ve ek süre isteklerini telefonlara bildirir (alerts.Hub).
type ClockAlerts interface {
	ClockChanged(forward bool)
	SetAsk(id int64, account, app string)
	ClearAsk(id int64)
}

type balanceParams struct {
	SID     string `json:"sid"`
	ID      int64  `json:"id"`
	App     string `json:"app"` // boş: bilgisayarın tamamı
	Minutes int    `json:"minutes"`
	Action  string `json:"action"`
	Skip    *bool  `json:"skip"`
	Request int64  `json:"request"`
}

func conflictReason(msg, reason string) *rpcError {
	return &rpcError{code: protocol.CodeConflict, message: msg, data: map[string]string{"reason": reason}}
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
		who := a.Name
		if app := appName(a, p); app != "" {
			who += ", " + app
		}
		switch msg.Method {
		case "balance.save":
			return fmt.Sprintf("%s: %d dk, %s", who, p.Minutes, actionName(p.Action))
		case "balance.answer":
			if p.Minutes == 0 {
				return who + ": ek süre reddedildi"
			}
			return fmt.Sprintf("%s: %d dk ek süre", who, p.Minutes)
		case "balance.skip":
			if p.Skip != nil && !*p.Skip {
				return who + ": yeniden uygula"
			}
			return who + ": bugün uygulama"
		}
		return who
	}
	return ""
}

// appName isteğin uygulamasıdır; bilgisayarın tamamıysa "".
func appName(a balance.AccountState, p balanceParams) string {
	for _, r := range a.Rules {
		if len(r.App.Keys) > 0 && (r.ID == p.ID || r.App.Keys[0] == p.App) {
			return r.App.Name
		}
	}
	for _, u := range a.Apps {
		if u.ID == p.App {
			return u.Name
		}
	}
	return p.App
}

// actionName eylemin günlükte görünen adıdır.
func actionName(a string) string {
	switch a {
	case balance.ActionWarn:
		return "uyar"
	case balance.ActionLock:
		return "kilitle"
	case balance.ActionDim:
		return "ekranı karart"
	case balance.ActionSleep:
		return "bilgisayarı uyut"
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
	case "balance.apps": // sınır konacak uygulamayı seçmek için; app.list ile aynı biçim
		return s.helperCall(context.Background(), "app.list", struct{}{})
	case "balance.save":
		if err = b.Save(context.Background(), p.SID, p.App, p.Minutes, p.Action); err == nil && s.d.Authz != nil {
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
	case "balance.ask":
		err = b.Ask("", p.ID)
	case "balance.answer":
		err = b.Answer(p.SID, p.ID, p.Request, p.Minutes)
	default:
		return nil, unknownMethod(msg.Method)
	}
	switch {
	case errors.Is(err, balance.ErrInvalid) && msg.Method == "balance.answer":
		return nil, newErr(protocol.CodeInvalidParams, "minutes 0, 15, 30 ya da 60 olmalı")
	case errors.Is(err, balance.ErrAnswered):
		return nil, conflictReason("İstek yanıtlanmış ya da günü geçmiş", "answered")
	case errors.Is(err, balance.ErrTooSoon):
		return nil, conflictReason("Yeniden istemek için birkaç dakika bekleyin", "too_soon")
	case errors.Is(err, balance.ErrInvalid):
		return nil, newErr(protocol.CodeInvalidParams, "minutes 1-1440, action warn, lock, dim ya da sleep olmalı")
	case errors.Is(err, balance.ErrUnknown):
		return nil, newErr(protocol.CodeInvalidParams, "hesap ya da sınır bulunamadı")
	case errors.Is(err, balance.ErrNoApp):
		return nil, unavailableReason("Uygulama bulunamadı; bilgisayarda oturum açıkken yeniden deneyin", "no_app")
	case errors.Is(err, balance.ErrTooMany):
		return nil, newErr(protocol.CodeConflict, "Bir hesaba en çok 50 sınır konabilir")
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
			x := map[string]any{"id": r.ID, "minutes": r.Minutes, "action": r.Action,
				"skipped": r.Skipped, "over": r.Over, "remainingSeconds": int(r.Remaining / time.Second)}
			if len(r.App.Keys) > 0 {
				x["app"] = map[string]any{"id": r.App.Keys[0], "name": r.App.Name}
			}
			if r.Extra > 0 {
				x["extraSeconds"] = int(r.Extra / time.Second)
			}
			if q := r.Ask; q != nil {
				x["request"] = map[string]any{"id": q.ID, "at": q.At.UTC().Format(time.RFC3339), "state": q.State, "minutes": q.Minutes}
			}
			rules = append(rules, x)
		}
		apps := make([]map[string]any, 0, len(a.Apps))
		for _, u := range a.Apps {
			apps = append(apps, map[string]any{"id": u.ID, "name": u.Name, "usedSeconds": int(u.Used / time.Second)})
		}
		x := map[string]any{"sid": a.SID, "name": a.Name, "admin": a.Admin, "current": a.Current,
			"day": a.Day, "usedSeconds": int(a.Used / time.Second), "rules": rules, "apps": apps}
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
		who := e.Account
		if e.App != "" {
			who += ", " + e.App
		}
		record("balance.reached", who+", "+actionName(e.Action))
	case balance.EventAsk:
		if !e.Again {
			who := e.Account
			if e.App != "" {
				who += ", " + e.App
			}
			record("balance.ask", who)
		}
		if s.d.ClockAlerts != nil {
			name := e.Account
			if i := strings.LastIndexByte(name, '\\'); i >= 0 {
				name = name[i+1:]
			}
			s.d.ClockAlerts.SetAsk(e.Ask, name, e.App)
		}
	case balance.EventAskDone:
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ClearAsk(e.Ask)
		}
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
