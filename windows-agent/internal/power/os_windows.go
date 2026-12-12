//go:build windows

package power

import (
	"errors"
	"fmt"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	modAdvapi32  = windows.NewLazySystemDLL("advapi32.dll")
	modPowrprof  = windows.NewLazySystemDLL("powrprof.dll")
	procInitiate = modAdvapi32.NewProc("InitiateSystemShutdownExW")
	procAbort    = modAdvapi32.NewProc("AbortSystemShutdownW")
	procSuspend  = modPowrprof.NewProc("SetSuspendState")
	procPwrCaps  = modPowrprof.NewProc("GetPwrCapabilities")
)

const (
	shtdnReasonPlanned = 0x80000000 // SHTDN_REASON_FLAG_PLANNED | MAJOR_OTHER | MINOR_OTHER

	errorNoShutdownInProgress = windows.Errno(1116)
)

// WindowsOS gerçek Windows güç çağrılarını yapar. Servis (SYSTEM) olarak
// çalışmalıdır; SeShutdownPrivilege her çağrıdan önce etkinleştirilir.
type WindowsOS struct{}

func enableShutdownPrivilege() error {
	var token windows.Token
	if err := windows.OpenProcessToken(windows.CurrentProcess(), windows.TOKEN_ADJUST_PRIVILEGES|windows.TOKEN_QUERY, &token); err != nil {
		return fmt.Errorf("OpenProcessToken: %w", err)
	}
	defer token.Close()
	var luid windows.LUID
	if err := windows.LookupPrivilegeValue(nil, windows.StringToUTF16Ptr("SeShutdownPrivilege"), &luid); err != nil {
		return fmt.Errorf("LookupPrivilegeValue: %w", err)
	}
	tp := windows.Tokenprivileges{PrivilegeCount: 1}
	tp.Privileges[0] = windows.LUIDAndAttributes{Luid: luid, Attributes: windows.SE_PRIVILEGE_ENABLED}
	if err := windows.AdjustTokenPrivileges(token, false, &tp, 0, nil, nil); err != nil {
		return fmt.Errorf("AdjustTokenPrivileges: %w", err)
	}
	return nil
}

// systemShutdownArgs, InitiateSystemShutdownExW'nin dwTimeout,
// bForceAppsClosed ve bRebootAfterShutdown değerleridir.
//
// InitiateShutdownW kullanılmaz: gecikme > 0 iken SHUTDOWN_FORCE_SELF ister,
// SYSTEM'den çağrıldığında oturum açık kullanıcıyı "başka kullanıcı" sayıp
// FORCE_OTHERS (uygulamaları zorla kapatma) olmadan reddeder.
// InitiateSystemShutdownExW gecikmede Windows uyarısını gösterir,
// AbortSystemShutdownW ile iptal edilir; zorlamasızken kaydedilmemiş işi olan
// uygulama kapatmayı bekletebilir (ADR-0021).
func systemShutdownArgs(restart bool, delay time.Duration, force bool) (timeout uint32, forceApps, reboot uintptr) {
	timeout = uint32(delay / time.Second)
	if force {
		forceApps = 1
	}
	if restart {
		reboot = 1
	}
	return
}

func (WindowsOS) Shutdown(restart bool, delay time.Duration, force bool, message string) error {
	if err := enableShutdownPrivilege(); err != nil {
		return err
	}
	msg, err := windows.UTF16PtrFromString(message)
	if err != nil {
		return err
	}
	timeout, forceApps, reboot := systemShutdownArgs(restart, delay, force)
	r, _, e := procInitiate.Call(0, uintptr(unsafe.Pointer(msg)), uintptr(timeout), forceApps, reboot, uintptr(shtdnReasonPlanned))
	if r == 0 {
		return fmt.Errorf("InitiateSystemShutdownExW: %w", e)
	}
	return nil
}

func (WindowsOS) Abort() error {
	if err := enableShutdownPrivilege(); err != nil {
		return err
	}
	r, _, e := procAbort.Call(0)
	if r == 0 {
		if errors.Is(e, errorNoShutdownInProgress) {
			return ErrNoPending
		}
		return fmt.Errorf("AbortSystemShutdownW: %w", e)
	}
	return nil
}

func (WindowsOS) Suspend(hibernate bool) error {
	if err := enableShutdownPrivilege(); err != nil {
		return err
	}
	var h uintptr
	if hibernate {
		h = 1
	}
	r, _, e := procSuspend.Call(h, 0, 0)
	if r == 0 {
		return fmt.Errorf("SetSuspendState: %w", e)
	}
	return nil
}

// HibernateAvailable, S4 destekleniyor ve hazırda bekletme dosyası varsa true.
func (WindowsOS) HibernateAvailable() bool {
	// SYSTEM_POWER_CAPABILITIES BOOLEAN alanlarla başlar: [6]=SystemS4,
	// [8]=HiberFilePresent. Yapı 76 bayttır; pay bırakılır.
	var caps [128]byte
	r, _, _ := procPwrCaps.Call(uintptr(unsafe.Pointer(&caps[0])))
	if r == 0 {
		return false
	}
	return caps[6] != 0 && caps[8] != 0
}
