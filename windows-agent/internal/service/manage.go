package service

import (
	"errors"
	"fmt"
	"time"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/eventlog"
	"golang.org/x/sys/windows/svc/mgr"
)

var (
	// ErrAccessDenied: servis yöneticisi işlemi yönetici yetkisi istiyor.
	ErrAccessDenied = errors.New("yönetici yetkisi gerekli")
	// ErrAlreadyInstalled: aynı adla servis zaten kayıtlı.
	ErrAlreadyInstalled = errors.New("servis zaten kurulu")
	// ErrNotInstalled: bu adla kayıtlı servis yok.
	ErrNotInstalled = errors.New("servis kurulu değil")
)

func connect() (*mgr.Mgr, error) {
	m, err := mgr.Connect()
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return nil, ErrAccessDenied
	}
	return m, err
}

// Install, exePath'i otomatik başlayan bir servis olarak kaydeder, hata halinde
// 5 sn sonra yeniden başlatma (3 kez) ayarlar ve servisi başlatır.
func Install(exePath string) error {
	m, err := connect()
	if err != nil {
		return err
	}
	defer m.Disconnect()

	if s, err := m.OpenService(Name); err == nil {
		s.Close()
		return ErrAlreadyInstalled
	}

	s, err := m.CreateService(Name, exePath, mgr.Config{
		StartType:   mgr.StartAutomatic,
		DisplayName: DisplayName,
		Description: Description,
	}, "run")
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return ErrAccessDenied
	}
	if err != nil {
		return fmt.Errorf("servis oluşturulamadı: %w", err)
	}
	defer s.Close()
	// Başlangıç hataları (örn. güvenilmeyen veri klasörü) log açılamadan olay günlüğüne yazılır.
	_ = eventlog.InstallAsEventCreate(Name, eventlog.Error|eventlog.Warning|eventlog.Info)

	restart := mgr.RecoveryAction{Type: mgr.ServiceRestart, Delay: 5 * time.Second}
	if err := s.SetRecoveryActions([]mgr.RecoveryAction{restart, restart, restart}, uint32((24 * time.Hour).Seconds())); err != nil {
		return fmt.Errorf("kurtarma ayarları yapılamadı: %w", err)
	}
	// Worker hatayla dönünce Execute çıkış kodu 1 ile temiz durur; bu bayrak olmadan
	// servis yöneticisi bunu "çökme" saymaz ve yeniden başlatma eylemleri çalışmaz.
	if err := s.SetRecoveryActionsOnNonCrashFailures(true); err != nil {
		return fmt.Errorf("kurtarma ayarları yapılamadı: %w", err)
	}
	if err := s.Start(); err != nil {
		return fmt.Errorf("servis kuruldu ama başlatılamadı: %w", err)
	}
	return nil
}

// Uninstall, servisi durdurur (çalışıyorsa, en fazla 15 sn bekler) ve kaydını siler.
func Uninstall() error {
	m, err := connect()
	if err != nil {
		return err
	}
	defer m.Disconnect()

	s, err := m.OpenService(Name)
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return ErrAccessDenied
	}
	if err != nil {
		return ErrNotInstalled
	}
	defer s.Close()

	if st, err := s.Control(svc.Stop); err == nil {
		deadline := time.Now().Add(15 * time.Second)
		for st.State != svc.Stopped && time.Now().Before(deadline) {
			time.Sleep(300 * time.Millisecond)
			if st, err = s.Query(); err != nil {
				break
			}
		}
	}
	if err := s.Delete(); err != nil {
		if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
			return ErrAccessDenied
		}
		return fmt.Errorf("servis silinemedi: %w", err)
	}
	_ = eventlog.Remove(Name)
	return nil
}
