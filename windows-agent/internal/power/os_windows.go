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
	modWtsapi32  = windows.NewLazySystemDLL("wtsapi32.dll")
	procInitiate = modAdvapi32.NewProc("InitiateShutdownW")
	procAbort    = modAdvapi32.NewProc("AbortSystemShutdownW")
	procSuspend  = modPowrprof.NewProc("SetSuspendState")
	procPwrCaps  = modPowrprof.NewProc("GetPwrCapabilities")
	procLogoff   = modWtsapi32.NewProc("WTSLogoffSession")
)

const (
	shutdownForceOthers = 0x00000001
	shutdownRestart     = 0x00000004
	shutdownPoweroff    = 0x00000008
	shtdnReasonPlanned  = 0x80000000 // SHTDN_REASON_FLAG_PLANNED | MAJOR_OTHER | MINOR_OTHER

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

func (WindowsOS) Shutdown(restart bool, delay time.Duration, force bool, message string) error {
	if err := enableShutdownPrivilege(); err != nil {
		return err
	}
	flags := uint32(shutdownPoweroff)
	if restart {
		flags = shutdownRestart
	}
	if force {
		flags |= shutdownForceOthers
	}
	msg, err := windows.UTF16PtrFromString(message)
	if err != nil {
		return err
	}
	r, _, _ := procInitiate.Call(0, uintptr(unsafe.Pointer(msg)), uintptr(delay/time.Second), uintptr(flags), uintptr(shtdnReasonPlanned))
	if r != 0 {
		return fmt.Errorf("InitiateShutdownW: %w", windows.Errno(r))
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

// Logoff oturumu WTSLogoffSession ile kapatır. Bu API uygulamalara kaydetme
// fırsatı vermez; zorlamasız oturum kapatma oturum yardımcısında yapılır.
func (WindowsOS) Logoff(sessionID uint32, force bool) error {
	r, _, e := procLogoff.Call(0, uintptr(sessionID), 0)
	if r == 0 {
		return fmt.Errorf("WTSLogoffSession: %w", e)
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
