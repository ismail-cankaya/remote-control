// Package service, rc-service'in Windows servis yaşam döngüsünü (başlat, durdur, kur, kaldır) yönetir.
package service

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/debug"

	"remotecontrol/windows-agent/internal/version"
)

const (
	Name        = "RemoteControlAgent"
	DisplayName = "Remote Control Agent"
	Description = "Uzaktan kontrol ajanı"
)

// Worker, servisin asıl işidir. ctx servis durdurulunca iptal edilir; Worker o zaman dönmelidir.
// Faz 1'den itibaren agent.Run.
type Worker func(ctx context.Context, log *slog.Logger) error

// Idle, ctx iptal edilene kadar bekleyen Worker'dır (Faz 0).
func Idle(ctx context.Context, _ *slog.Logger) error {
	<-ctx.Done()
	return nil
}

// Run, servisi çalıştırır: isDebug ise konsolda (Ctrl+C durdurur), değilse Windows servis yöneticisi altında.
// onSessionChange (nil olabilir) her SERVICE_CONTROL_SESSIONCHANGE bildiriminde çağrılır; konsolda
// bildirim gelmez, oturum yöneticisinin yoklaması devreye girer.
func Run(isDebug bool, log *slog.Logger, worker Worker, onSessionChange func()) error {
	h := &handler{log: log, worker: worker, onSessionChange: onSessionChange}
	if isDebug {
		return debug.Run(Name, h)
	}
	return svc.Run(Name, h)
}

type handler struct {
	log         *slog.Logger
	worker      Worker
	stopTimeout time.Duration // durdurmada worker'ı bekleme sınırı

	onSessionChange func()
}

// Execute, svc.Handler arayüzünü uygular.
func (h *handler) Execute(_ []string, req <-chan svc.ChangeRequest, status chan<- svc.Status) (bool, uint32) {
	status <- svc.Status{State: svc.StartPending}
	if h.stopTimeout == 0 {
		h.stopTimeout = 10 * time.Second
	}

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := make(chan error, 1)
	go func() { done <- h.worker(ctx, h.log) }()

	status <- svc.Status{State: svc.Running, Accepts: svc.AcceptStop | svc.AcceptShutdown | svc.AcceptSessionChange}
	h.log.Info("servis başladı", "version", version.Version)

	for {
		select {
		case c := <-req:
			switch c.Cmd {
			case svc.Interrogate:
				status <- c.CurrentStatus
			case svc.SessionChange:
				h.log.Info("oturum değişikliği", "event", c.EventType)
				if h.onSessionChange != nil {
					h.onSessionChange()
				}
			case svc.Stop, svc.Shutdown:
				status <- svc.Status{State: svc.StopPending, WaitHint: uint32(h.stopTimeout.Milliseconds())}
				cancel()
				select {
				case err := <-done:
					if err != nil {
						h.log.Error("worker hatayla durdu", "err", err)
					}
				case <-time.After(h.stopTimeout):
					h.log.Error("worker zamanında durmadı", "sınır", h.stopTimeout)
					return false, 1
				}
				h.log.Info("servis durdu")
				return false, 0
			}
		case err := <-done:
			// Durdurma istenmeden dönen worker (nil dahil) hatadır: çıkış 1 → kurtarma yeniden başlatır.
			if err == nil {
				err = errors.New("worker durdurma istenmeden döndü")
			}
			h.log.Error("worker beklenmedik şekilde durdu", "err", err)
			return false, 1
		}
	}
}
