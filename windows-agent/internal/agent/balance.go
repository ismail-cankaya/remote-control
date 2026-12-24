package agent

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"time"

	"remotecontrol/windows-agent/internal/balance"
	"remotecontrol/windows-agent/internal/db"
)

var errNoHelper = errors.New("oturum yardımcısı bağlı değil")

// openBalance süre sayacını bu bilgisayarın oturumlarına ve yardımcısına bağlar (ADR-0068).
func openBalance(d *db.DB, hs helperSource, log *slog.Logger) (*balance.Engine, error) {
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
				Idle  int  `json:"idleSeconds"`
				Sound bool `json:"sound"`
			}
			if err != nil || json.Unmarshal(raw, &r) != nil {
				return balance.Activity{}, false
			}
			return balance.Activity{Idle: time.Duration(r.Idle) * time.Second, Sound: r.Sound}, true
		},
		Notify: func(ctx context.Context, session uint32, n balance.Notice) error {
			_, err := call(ctx, session, "balance.notice", map[string]any{"kind": n.Kind, "action": n.Action,
				"leftSeconds": int(n.Left / time.Second), "inSeconds": int(n.In / time.Second)})
			return err
		},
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
