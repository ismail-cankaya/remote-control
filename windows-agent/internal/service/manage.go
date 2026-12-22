package service

import (
	"errors"
	"fmt"
	"path/filepath"
	"time"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/eventlog"
	"golang.org/x/sys/windows/svc/mgr"

	"remotecontrol/windows-agent/internal/config"
	"remotecontrol/windows-agent/internal/paths"
	"remotecontrol/windows-agent/internal/sas"
)

var (
	// ErrAccessDenied: servis yöneticisi işlemi yönetici yetkisi istiyor.
	ErrAccessDenied = errors.New("yönetici yetkisi gerekli")
	// ErrAlreadyInstalled: aynı adla servis zaten kayıtlı.
	ErrAlreadyInstalled = errors.New("servis zaten kurulu")
	// ErrNotInstalled: bu adla kayıtlı servis yok.
	ErrNotInstalled = errors.New("servis kurulu değil")
	// ErrMarkedForDelete: servis silinmek üzere işaretli; yeniden başlatma gerekir.
	ErrMarkedForDelete = errors.New("servis silinmek üzere işaretli")
)

func connect() (*mgr.Mgr, error) {
	m, err := mgr.Connect()
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return nil, ErrAccessDenied
	}
	return m, err
}

// Install, exePath'i otomatik başlayan bir servis olarak kaydeder, hata halinde
// 5 sn sonra yeniden başlatma (3 kez) ayarlar, güvenlik duvarında port için (yalnız Private)
// gelen kural açar ve servisi başlatır. Başlatmadan önceki bir adım başarısız olursa
// servis kaydı geri alınır.
func Install(exePath string, port int) (err error) {
	m, err := connect()
	if err != nil {
		return err
	}
	defer m.Disconnect()

	// Ön OpenService denetimi yok: silinmek üzere işaretli kayıt OpenService'te başarılı
	// görünür ve "zaten kurulu" sanılırdı. CreateService ayırır: kurulu → SERVICE_EXISTS,
	// işaretli → MARKED_FOR_DELETE (kaldırmadan hemen sonra, tutamaçlar kapanınca kalkar;
	// kısa süre yeniden denenir).
	var s *mgr.Service
	err = createWithRetry(func() error {
		var e error
		s, e = m.CreateService(Name, exePath, mgr.Config{
			StartType:   mgr.StartAutomatic,
			DisplayName: DisplayName,
			Description: Description,
		}, "run")
		return e
	}, markedForDeleteWait, 250*time.Millisecond)
	if err != nil {
		return err
	}
	defer s.Close()
	started := false
	defer func() {
		if err != nil && !started {
			_ = s.Delete() // yarım kurulum bırakma
			_ = runNetsh(firewallArgs("delete", 0, ""))
		}
	}()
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
	_ = runNetsh(firewallArgs("delete", 0, "")) // önceki kurulumdan kalan kural
	if err := runNetsh(firewallArgs("add", port, exePath)); err != nil {
		return fmt.Errorf("güvenlik duvarı kuralı eklenemedi: %w", err)
	}
	if err := runNetsh(firewallUDPArgs(exePath)); err != nil {
		return fmt.Errorf("güvenlik duvarı UDP kuralı eklenemedi: %w", err)
	}
	started = true // bundan sonra servis kurulu kalır; başlatma hatası ayrıca bildirilir
	if err := s.Start(); err != nil {
		return fmt.Errorf("servis kuruldu ama başlatılamadı (olay günlüğüne bakın): %w", err)
	}
	return nil
}

// createWithRetry, create'i kayıt "silinmek üzere işaretli" olduğu sürece timeout'a kadar
// yeniden dener ve sonucu createErr ile eşler.
func createWithRetry(create func() error, timeout, interval time.Duration) error {
	return createErr(retryWhile(create,
		func(e error) bool { return errors.Is(e, windows.ERROR_SERVICE_MARKED_FOR_DELETE) },
		timeout, interval))
}

// createErr, CreateService hatasını çıkış koduna bağlanan hatalara çevirir.
func createErr(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, windows.ERROR_SERVICE_EXISTS):
		return ErrAlreadyInstalled
	case errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE):
		return ErrMarkedForDelete
	case errors.Is(err, windows.ERROR_ACCESS_DENIED):
		return ErrAccessDenied
	}
	return fmt.Errorf("servis oluşturulamadı: %w", err)
}

// markedForDeleteWait, silinen servis kaydının gerçekten kalkmasının beklendiği en uzun süre.
const markedForDeleteWait = 10 * time.Second

// Uninstall, servisi durdurur (çalışıyorsa, en fazla 15 sn bekler), kaydını siler ve
// kaydın kalkmasını bekler (en fazla 10 sn): hemen ardından Install çalışabilir.
func Uninstall() error {
	m, err := connect()
	if err != nil {
		return err
	}
	defer m.Disconnect()

	s, err := m.OpenService(Name)
	switch {
	case errors.Is(err, windows.ERROR_ACCESS_DENIED):
		return ErrAccessDenied
	case errors.Is(err, windows.ERROR_SERVICE_DOES_NOT_EXIST):
		return ErrNotInstalled
	case err != nil:
		return fmt.Errorf("servis açılamadı: %w", err)
	}
	closed := false
	defer func() {
		if !closed {
			s.Close()
		}
	}()

	stopped := true
	if st, err := s.Control(svc.Stop); err == nil {
		deadline := time.Now().Add(15 * time.Second)
		for st.State != svc.Stopped && time.Now().Before(deadline) {
			time.Sleep(300 * time.Millisecond)
			if st, err = s.Query(); err != nil {
				break
			}
		}
		stopped = st.State == svc.Stopped
	}
	if err := s.Delete(); err != nil {
		if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
			return ErrAccessDenied
		}
		if errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE) {
			return ErrMarkedForDelete
		}
		return fmt.Errorf("servis silinemedi: %w", err)
	}
	s.Close() // kendi tutamacımız da kaydın silinmesini bekletir
	closed = true
	_ = eventlog.Remove(Name)
	_ = runNetsh(firewallArgs("delete", 0, ""))
	cleanupSasPolicy()
	if !stopped {
		return ErrMarkedForDelete // durmadığı için kayıt ancak yeniden başlatmada silinir
	}
	errStill := errors.New("kayıt duruyor")
	err = retryWhile(func() error {
		s2, err := m.OpenService(Name)
		if err != nil {
			return nil // kayıt kalktı (ya da açılamıyor: bekleyecek bir şey yok)
		}
		s2.Close()
		return errStill
	}, func(e error) bool { return e == errStill }, markedForDeleteWait, 250*time.Millisecond)
	if err != nil {
		return ErrMarkedForDelete // başka bir tutamaç (örn. açık Hizmetler penceresi) bekletiyor
	}
	return nil
}

// cleanupSasPolicy ajanın açtığı Ctrl+Alt+Del ilkesini geri alır. İzin kayıtlı kalır:
// güncellemede yeni servis açılışta ilkeyi yeniden uygular.
func cleanupSasPolicy() {
	dir, err := paths.DataDir()
	if err != nil {
		return
	}
	s, err := config.OpenSettings(filepath.Join(dir, "config.json"))
	if err != nil {
		return
	}
	_ = sas.Cleanup(s, sas.RegistryPolicy{})
}
