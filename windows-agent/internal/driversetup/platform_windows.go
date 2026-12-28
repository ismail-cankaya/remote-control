//go:build windows

package driversetup

import (
	"errors"
	"os/exec"
	"path/filepath"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

// usbip-win2'nin Inno Setup kimliği (userspace/innosetup/setup.iss AppGUID).
const usbipUninstallKey = `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{199505b0-b93d-4521-a8c7-897818e0205a}_is1`

// Motorun kendi yazdığı kaldırma kaydı (network-guard internal/win).
const guardUninstallKey = `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\NetworkGuard`

// Dijital denge motorunun kaldırma kaydı (digital-balance internal/win).
const balanceUninstallKey = `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DigitalBalance`

const mutexName = `Global\RemoteControlGamepadDriverSetup`

const guardMutexName = `Global\RemoteControlNetworkGuardSetup`

const balanceMutexName = `Global\RemoteControlDigitalBalanceSetup`

const updateMutexName = `Global\RemoteControlUpdate`

// Windows, gerçek [Platform]. Mutex boşsa oyun kolu kurulumunun kilidi.
type Windows struct{ Mutex string }

// GuardWindows Güvenlik ağı kurulumunun kendi kilidini kullanır.
var GuardWindows = Windows{Mutex: guardMutexName}

// BalanceWindows Dijital denge kurulumunun kendi kilidini kullanır.
var BalanceWindows = Windows{Mutex: balanceMutexName}

// UpdateWindows uygulama güncellemesinin kendi kilidini kullanır.
var UpdateWindows = Windows{Mutex: updateMutexName}

// StartDetached programı başlatır, bitmesini beklemez.
func StartDetached(path string, args ...string) error {
	cmd := exec.Command(path, args...)
	cmd.Dir = filepath.Dir(path)
	if err := cmd.Start(); err != nil {
		return err
	}
	return cmd.Process.Release()
}

func (w Windows) mutex() *uint16 {
	name := w.Mutex
	if name == "" {
		name = mutexName
	}
	p, _ := windows.UTF16PtrFromString(name)
	return p
}

func (w Windows) Lock() (func(), bool) {
	h, err := windows.CreateMutex(nil, false, w.mutex())
	if err != nil { // ERROR_ALREADY_EXISTS dahil
		if h != 0 {
			windows.CloseHandle(h)
		}
		return nil, false
	}
	return func() { windows.CloseHandle(h) }, true
}

// Running, şu an bir kurulum sürüyor mu. Yönetici olmayan da sorabilir.
func (w Windows) Running() bool {
	h, err := windows.OpenMutex(windows.SYNCHRONIZE, false, w.mutex())
	if err == nil {
		windows.CloseHandle(h)
		return true
	}
	return errors.Is(err, windows.ERROR_ACCESS_DENIED)
}

// BootTime, Windows'un son yeniden başlatılmasıdır (hızlı başlatmayla kapatıp açmak sayılmaz).
func BootTime() time.Time { return time.Now().Add(-windows.DurationSinceBoot()) }

func (Windows) UsbipVersion() string { return uninstallVersion(usbipUninstallKey) }

// GuardVersion kurulu Güvenlik ağı motorunun sürümüdür; kurulu değilse boş.
func GuardVersion() string { return uninstallVersion(guardUninstallKey) }

// GuardProgram motorun kurulu programıdır. Yol kayıttan okunmaz: Program Files'a yalnız yönetici yazar.
func GuardProgram() (string, error) {
	d, err := windows.KnownFolderPath(windows.FOLDERID_ProgramFiles, 0)
	return filepath.Join(d, "Network Guard", guardExe), err
}

// BalanceVersion kurulu Dijital denge motorunun sürümüdür; kurulu değilse boş.
func BalanceVersion() string { return uninstallVersion(balanceUninstallKey) }

// BalanceProgram motorun kurulu programıdır; yolu GuardProgram gibi kayıttan okunmaz.
func BalanceProgram() (string, error) {
	d, err := windows.KnownFolderPath(windows.FOLDERID_ProgramFiles, 0)
	return filepath.Join(d, "Digital Balance", balanceExe), err
}

func uninstallVersion(key string) string {
	k, err := registry.OpenKey(registry.LOCAL_MACHINE, key, registry.QUERY_VALUE)
	if err != nil {
		return ""
	}
	defer k.Close()
	v, _, _ := k.GetStringValue("DisplayVersion")
	return v
}

func (Windows) CheckSignature(path string) error {
	p, err := windows.UTF16PtrFromString(path)
	if err != nil {
		return err
	}
	file := &windows.WinTrustFileInfo{Size: uint32(unsafe.Sizeof(windows.WinTrustFileInfo{})), FilePath: p}
	data := &windows.WinTrustData{
		Size: uint32(unsafe.Sizeof(windows.WinTrustData{})), UIChoice: windows.WTD_UI_NONE,
		RevocationChecks: windows.WTD_REVOKE_NONE, UnionChoice: windows.WTD_CHOICE_FILE,
		FileOrCatalogOrBlobOrSgnrOrCert: unsafe.Pointer(file), StateAction: windows.WTD_STATEACTION_VERIFY,
	}
	err = windows.WinVerifyTrustEx(windows.InvalidHWND, &windows.WINTRUST_ACTION_GENERIC_VERIFY_V2, data)
	data.StateAction = windows.WTD_STATEACTION_CLOSE
	_ = windows.WinVerifyTrustEx(windows.InvalidHWND, &windows.WINTRUST_ACTION_GENERIC_VERIFY_V2, data)
	if errors.Is(err, syscall.Errno(windows.TRUST_E_NOSIGNATURE)) {
		return nil
	}
	return err
}

func (Windows) Run(path string, args ...string) (int, error) {
	cmd := exec.Command(path, args...)
	err := cmd.Run()
	var exit *exec.ExitError
	if errors.As(err, &exit) {
		return exit.ExitCode(), nil
	}
	return 0, err
}
