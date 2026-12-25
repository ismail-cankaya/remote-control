package main

import (
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"time"

	"remotecontrol/windows-agent/internal/driversetup"
)

// reopenAfterUpdate, bu oturumda başlatılan güncelleme bitince uygulamayı yeniden açar (ADR-0094).
// Kurulum paketi açamaz: o yönetici olarak, belki başka bir hesapla çalışır.
func reopenAfterUpdate(session uint32, log *slog.Logger) {
	self, err := os.Executable()
	if err != nil {
		return
	}
	dir := filepath.Dir(self)
	if !driversetup.ReadUpdate(dir).Reopen(session, time.Now()) {
		return
	}
	cmd := exec.Command(filepath.Join(dir, "app", "rc_desktop.exe"))
	if err := cmd.Start(); err != nil {
		log.Warn("güncellemeden sonra uygulama açılamadı", "err", err)
		return
	}
	go func() { _ = cmd.Wait() }()
}
