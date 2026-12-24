package agent

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"time"

	"remotecontrol/windows-agent/internal/balance"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/shade"
)

var errNoHelper = errors.New("oturum yardımcısı bağlı değil")

// openBalance süre sayacını bu bilgisayarın oturumlarına ve yardımcısına bağlar (ADR-0068).
func openBalance(d *db.DB, hs helperSource, sm *shade.Manager, sleep func() error, log *slog.Logger) (*balance.Engine, error) {
	call := func(ctx context.Context, session uint32, method string, params any) (json.RawMessage, error) {
		h := hs.Helper()
		if h == nil || h.SessionID() != session {
			return nil, errNoHelper
		}
		return h.Call(ctx, method, params)
	}
	return balance.Open(balance.Options{
		DB: d, Log: log,
		Sessions: balance.Sessions, Accounts: balance.Accounts, Disconnect: balance.Disconnect,
		Zone: balance.Zone, Offset: balance.Offset, Uptime: balance.Uptime, Awake: balance.Awake,
		Activity: func(ctx context.Context, session uint32) (balance.Activity, bool) {
			raw, err := call(ctx, session, "balance.activity", nil)
			var r struct {
				Idle  int          `json:"idleSeconds"`
				Sound bool         `json:"sound"`
				App   *balance.App `json:"app"`
				Ask   int64        `json:"ask"`
			}
			if err != nil || json.Unmarshal(raw, &r) != nil {
				return balance.Activity{}, false
			}
			return balance.Activity{Idle: time.Duration(r.Idle) * time.Second, Sound: r.Sound, App: r.App, Ask: r.Ask}, true
		},
		Resolve: func(ctx context.Context, id string) (a balance.App, err error) {
			h := hs.Helper()
			if h == nil {
				return a, errNoHelper
			}
			raw, err := h.Call(ctx, "balance.resolve", map[string]any{"id": id})
			if err == nil {
				err = json.Unmarshal(raw, &a)
			}
			return a, err
		},
		Notify: func(ctx context.Context, session uint32, n balance.Notice) error {
			_, err := call(ctx, session, "balance.notice", map[string]any{"kind": n.Kind, "action": n.Action, "app": n.App, "ask": n.Ask, "hours": n.Hours,
				"leftSeconds": int(n.Left / time.Second), "inSeconds": int(n.In / time.Second)})
			return err
		},
		Front: func(ctx context.Context, session uint32) (*balance.App, bool) {
			raw, err := sm.Call(ctx, session, "shade.front", nil)
			var r struct {
				App *balance.App `json:"app"`
			}
			if err != nil || json.Unmarshal(raw, &r) != nil {
				return nil, false
			}
			return r.App, true
		},
		Shade: func(ctx context.Context, session uint32, v *balance.Shade) (bool, error) {
			if v == nil {
				return false, sm.Hide(ctx, session)
			}
			raw, err := sm.Call(ctx, session, "shade.show", v)
			var r struct {
				Asked bool `json:"asked"`
			}
			if err == nil {
				err = json.Unmarshal(raw, &r)
			}
			return r.Asked, err
		},
		Sleep: sleep,
		Lock: func(ctx context.Context, session uint32) error {
			_, err := call(ctx, session, "session.lock", nil)
			return err
		},
	})
}

// limits, sayacı yetki kapısına bağlar; sayaç açılmadan önce ve açılamazsa kural yoktur.
type limits struct{ e *balance.Engine }

// needAccount: bilgisayarda süre sınırı varsa Yönetici Modu yalnız ekrandaki kişi sınırsız bir
// Windows yöneticisiyse kendi parolasıyla açılır. Sınırsız ikinci bir standart hesap da yetmez.
func (l *limits) needAccount(user string) bool {
	if l.e == nil || !l.e.AnyLimits() {
		return false
	}
	if user == "" {
		return true
	}
	sid, err := balance.SIDOf(user)
	return err != nil || l.e.Limited(sid) || !balance.IsAdmin(sid)
}

func (l *limits) allowed(sid string) bool { return l.e == nil || !l.e.Limited(sid) }
