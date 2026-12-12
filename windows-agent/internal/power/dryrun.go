package power

import (
	"log/slog"
	"time"
)

// DryRunOS hiçbir şeyi gerçekten yapmaz, yalnız loglar. rc-testagent ve
// testler kullanır.
type DryRunOS struct {
	Log *slog.Logger
	// Hibernate, HibernateAvailable sonucunu belirler.
	Hibernate bool
}

func (d DryRunOS) log() *slog.Logger {
	if d.Log == nil {
		return slog.Default()
	}
	return d.Log
}

func (d DryRunOS) Shutdown(restart bool, delay time.Duration, force bool, message string) error {
	d.log().Info("dry-run: kapatma", "restart", restart, "delay", delay, "force", force, "message", message)
	return nil
}

func (d DryRunOS) Abort() error {
	d.log().Info("dry-run: kapatma iptali")
	return nil
}

func (d DryRunOS) Suspend(hibernate bool) error {
	d.log().Info("dry-run: uyku", "hibernate", hibernate)
	return nil
}

func (d DryRunOS) Logoff(sessionID uint32, force bool) error {
	d.log().Info("dry-run: oturumu kapatma", "session", sessionID, "force", force)
	return nil
}

func (d DryRunOS) HibernateAvailable() bool { return d.Hibernate }
