//go:build windows

package screenhelper

import (
	"fmt"
	"strings"
	"sync"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	user32                       = windows.NewLazySystemDLL("user32.dll")
	procOpenInputDesktop         = user32.NewProc("OpenInputDesktop")
	procOpenDesktopW             = user32.NewProc("OpenDesktopW")
	procCloseDesktop             = user32.NewProc("CloseDesktop")
	procSetThreadDesktop         = user32.NewProc("SetThreadDesktop")
	procGetUserObjectInformation = user32.NewProc("GetUserObjectInformationW")
	procGetForegroundWindow      = user32.NewProc("GetForegroundWindow")
	procGetCursorPos             = user32.NewProc("GetCursorPos")
	procWindowFromPoint          = user32.NewProc("WindowFromPoint")
	procGetAncestor              = user32.NewProc("GetAncestor")
	procGetWindowThreadProcessId = user32.NewProc("GetWindowThreadProcessId")
	kernel32                     = windows.NewLazySystemDLL("kernel32.dll")
	procSetThreadExecutionState  = kernel32.NewProc("SetThreadExecutionState")
	procSendInput                = user32.NewProc("SendInput")
)

const (
	uoiName               = 2
	desktopReadObjects    = 0x0001
	desktopSwitchDesktop  = 0x0100
	genericAll            = 0x10000000
	esContinuous          = 0x80000000
	esSystemRequired      = 0x00000001
	esDisplayRequired     = 0x00000002
	securityMandatoryHigh = 0x3000
)

// IsSecureDesktop: Winlogon (UAC, kilit, Ctrl+Alt+Del) ve Screen-saver.
func IsSecureDesktop(name string) bool {
	return strings.EqualFold(name, "Winlogon") || strings.EqualFold(name, "Screen-saver")
}

// WinDesktops, giriş masaüstünü OpenInputDesktop ile okur.
type WinDesktops struct {
	mu   sync.Mutex
	last string
}

// Current giriş masaüstünün adını döner. Okunamazsa (ör. geçiş anında) güvenli sayılır.
func (d *WinDesktops) Current() (string, bool) {
	name, err := inputDesktopName()
	d.mu.Lock()
	defer d.mu.Unlock()
	if err != nil {
		if d.last == "" {
			return "Winlogon", true
		}
		return d.last, IsSecureDesktop(d.last)
	}
	d.last = name
	return name, IsSecureDesktop(name)
}

func inputDesktopName() (string, error) {
	h, _, e := procOpenInputDesktop.Call(0, 0, desktopReadObjects)
	if h == 0 {
		return "", fmt.Errorf("OpenInputDesktop: %w", e)
	}
	defer procCloseDesktop.Call(h)
	var buf [256]uint16
	var need uint32
	r, _, e := procGetUserObjectInformation.Call(h, uoiName, uintptr(unsafe.Pointer(&buf[0])),
		uintptr(len(buf)*2), uintptr(unsafe.Pointer(&need)))
	if r == 0 {
		return "", fmt.Errorf("GetUserObjectInformation: %w", e)
	}
	return windows.UTF16ToString(buf[:]), nil
}

// ThreadDesktop, çağıran iş parçacığını adı verilen masaüstüne taşır; önceki tutamacı kapatır.
// Yalnız giriş iş parçacığında kullanılır.
type ThreadDesktop struct{ h uintptr }

func (t *ThreadDesktop) Switch(name string) error {
	n, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return err
	}
	h, _, e := procOpenDesktopW.Call(uintptr(unsafe.Pointer(n)), 0, 0, genericAll)
	if h == 0 {
		return fmt.Errorf("OpenDesktop(%s): %w", name, e)
	}
	if r, _, e := procSetThreadDesktop.Call(h); r == 0 {
		procCloseDesktop.Call(h)
		return fmt.Errorf("SetThreadDesktop(%s): %w", name, e)
	}
	if t.h != 0 {
		procCloseDesktop.Call(t.h)
	}
	t.h = h
	return nil
}

// KeepDisplayOn, yayın sürerken ekranın ve sistemin uyumasını engeller (kapalı ekran
// yakalanamaz). Süreç çıkınca kendiliğinden düşer.
func KeepDisplayOn() {
	procSetThreadExecutionState.Call(esContinuous | esSystemRequired | esDisplayRequired)
	procSendInput = user32.NewProc("SendInput")
}

// WakeDisplay, uyuyan ekranı açar: KeepDisplayOn yalnız açık ekranı açık tutar. İmleci oynatmayan
// boş bir fare hareketi yeter.
func WakeDisplay() {
	in := windowsMouseInput{typ: 0, flags: 0x0001} // INPUT_MOUSE, MOUSEEVENTF_MOVE (0,0)
	procSendInput.Call(1, uintptr(unsafe.Pointer(&in)), unsafe.Sizeof(in))
}

// windowsMouseInput, INPUT yapısının fare biçimidir (amd64, 40 bayt).
type windowsMouseInput struct {
	typ    uint32
	_      uint32
	dx, dy int32
	data   uint32
	flags  uint32
	time   uint32
	_      uint32
	extra  uintptr
}

// IsSystem, sürecin SYSTEM belirteciyle çalışıp çalışmadığını söyler.
func IsSystem() bool {
	tu, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		return false
	}
	return tu.User.Sid.IsWellKnown(windows.WinLocalSystemSid)
}

// WinGate, ön plan penceresinin sürecinin bütünlük düzeyini okur.
type WinGate struct{}

// ForegroundElevated: ön plan penceresinin süreci High ya da üstü bütünlükteyse true.
// Süreç okunamazsa (korumalı süreç) güvenli tarafta kalınır: true.
func (WinGate) ForegroundElevated() bool {
	hwnd, _, _ := procGetForegroundWindow.Call()
	if hwnd == 0 {
		return false
	}
	return windowElevated(hwnd)
}

// CursorElevated: imlecin altındaki üst düzey pencerenin süreci High ya da üstüyse true.
// Pencere ya da süreç okunamazsa güvenli tarafta kalınır: true (imleç okunamazsa false).
func (WinGate) CursorElevated() bool {
	var pt struct{ X, Y int32 }
	if r, _, _ := procGetCursorPos.Call(uintptr(unsafe.Pointer(&pt))); r == 0 {
		return false
	}
	// WindowFromPoint POINT'i değerle alır: x64'te tek 64 bitlik yazmaç (X düşük, Y yüksek).
	packed := uint64(uint32(pt.X)) | uint64(uint32(pt.Y))<<32
	hwnd, _, _ := procWindowFromPoint.Call(uintptr(packed))
	if hwnd == 0 {
		return false
	}
	const gaRoot = 2
	if root, _, _ := procGetAncestor.Call(hwnd, gaRoot); root != 0 {
		hwnd = root
	}
	return windowElevated(hwnd)
}

func windowElevated(hwnd uintptr) bool {
	var pid uint32
	procGetWindowThreadProcessId.Call(hwnd, uintptr(unsafe.Pointer(&pid)))
	if pid == 0 {
		return false
	}
	level, err := processIntegrity(pid)
	if err != nil {
		return true
	}
	return level >= securityMandatoryHigh
}

func processIntegrity(pid uint32) (uint32, error) {
	ph, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return 0, err
	}
	defer windows.CloseHandle(ph)
	var tok windows.Token
	if err := windows.OpenProcessToken(ph, windows.TOKEN_QUERY, &tok); err != nil {
		return 0, err
	}
	defer tok.Close()
	var n uint32
	_ = windows.GetTokenInformation(tok, windows.TokenIntegrityLevel, nil, 0, &n)
	if n == 0 {
		return 0, fmt.Errorf("TokenIntegrityLevel boyutu okunamadı")
	}
	buf := make([]byte, n)
	if err := windows.GetTokenInformation(tok, windows.TokenIntegrityLevel, &buf[0], n, &n); err != nil {
		return 0, err
	}
	tml := (*windows.Tokenmandatorylabel)(unsafe.Pointer(&buf[0]))
	sid := tml.Label.Sid
	cnt := sid.SubAuthorityCount()
	if cnt == 0 {
		return 0, fmt.Errorf("bütünlük SID'i boş")
	}
	return sid.SubAuthority(uint32(cnt - 1)), nil
}
