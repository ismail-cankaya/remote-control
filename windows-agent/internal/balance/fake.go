package balance

import (
	"context"
	"log/slog"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
)

// OpenFake yalnız rc-testagent içindir: tek standart ve tek yönetici hesaplı bilgisayar;
// hiçbir şey kilitlenmez.
func OpenFake(d *db.DB, try func(string, func() error) error, log *slog.Logger) (*Engine, error) {
	start := time.Now()
	since := func() time.Duration { return time.Hour + time.Since(start) }
	return Open(Options{
		DB: d, Log: log,
		Sessions: func() ([]Session, error) { return []Session{{ID: 1, SID: "S-1-5-21-0-1001", Name: `TEST\cocuk`}}, nil },
		Activity: func(context.Context, uint32) (Activity, bool) {
			return Activity{App: &App{Keys: []string{"start:sahte"}, Name: "Sahte Uygulama"}}, true
		},
		Resolve: func(_ context.Context, id string) (App, error) {
			return App{Keys: []string{id}, Name: "Listedeki " + id}, nil
		},
		Installed:  func(context.Context) ([]App, error) { return []App{{Keys: []string{"start:eski"}, Name: "Eski"}}, nil },
		Notify:     func(context.Context, uint32, Notice) error { return nil },
		Lock:       func(context.Context, uint32) error { return nil },
		Shade:      func(context.Context, uint32, *Shade) (bool, error) { return false, nil },
		Sleep:      func() error { return nil },
		Disconnect: func(uint32) error { return nil },
		Accounts: func() ([]Account, error) {
			return []Account{{SID: "S-1-5-21-0-1001", Name: `TEST\cocuk`}, {SID: "S-1-5-21-0-1002", Name: `TEST\yonetici`, Admin: true}}, nil
		},
		Try: try,
		Windows: func(account, password string) (string, error) {
			account = strings.TrimPrefix(account, `TEST\`)
			if password == "" || account == "cocuk" && password == authz.FakePassword {
				return "", authz.ErrNotAdmin
			}
			return "S-1-5-21-0-1002", authz.FakeVerifier{}.VerifyAdmin(account, password)
		},
		Zone:   func() string { return "UTC" },
		Offset: func(string, time.Time) (int, bool) { return 0, true },
		Uptime: since, Awake: since, LockWait: time.Millisecond,
	})
}
