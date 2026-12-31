package agent

import (
	"context"
	"log/slog"
	"path/filepath"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/config"
	"remotecontrol/windows-agent/internal/db"
)

// consoleUser ekrandaki hesabın adıdır.
func (o Options) consoleUser() (string, error) {
	if o.FakeElevation {
		return authz.FakeConsoleUser()
	}
	id := windows.WTSGetActiveConsoleSessionId()
	if id == 0xFFFFFFFF {
		return "", authz.ErrNoSession
	}
	return authz.ConsoleUser(id)
}

// openAuthz veritabanını, denetim günlüğünü ve Yönetici Modu'nu açar. Bozuk veritabanı uzaktan
// kontrolü durdurmaz: yönetici isteyen işler ve veritabanını kullanan özellikler kapalı kalır;
// o zaman *db.DB nil döner.
func openAuthz(opt Options, settings *config.Settings, confirm func(context.Context, string) error, lim *limits, log *slog.Logger) (*authz.Manager, *db.DB, func()) {
	o := authz.Options{
		Log: log, Method: settings.ElevationMethod, Strict: settings.StrictMode, Confirm: confirm, Verifier: authz.LogonVerifier{},
		NeedAccount: lim.needAccount, Notice: lim.notice, Admins: authz.AdminLogon{Allowed: lim.allowed},
		Parent: lim.checkParent, ParentSet: lim.parentSet, LockedBy: lim.lockedBy, Permitted: lim.permitted, Key: lim.keyGrant,
		Idle:        func() time.Duration { return time.Duration(settings.ElevationIdleMinutes()) * time.Minute },
		ConsoleUser: opt.consoleUser,
	}
	if opt.FakeElevation {
		o.Verifier, o.Admins = authz.FakeVerifier{}, authz.FakeVerifier{}
	}
	closeDB := func() {}
	d, err := db.Open(filepath.Join(opt.DataDir, "data.db"))
	if err != nil {
		log.Error("veritabanı açılamadı; Yönetici Modu kapalı", "err", err)
	} else {
		closeDB = func() { _ = d.Close() }
		o.DB = d
		if o.Audit, err = audit.Open(d, nil); err != nil {
			log.Error("denetim günlüğü açılamadı; Yönetici Modu kapalı", "err", err)
		}
	}
	m, err := authz.NewManager(o)
	if err != nil {
		log.Error("Yönetici Modu açılamadı", "err", err)
	}
	return m, d, closeDB
}
