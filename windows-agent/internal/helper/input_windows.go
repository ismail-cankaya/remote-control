//go:build windows

package helper

import (
	"fmt"
	"math"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/screen/input"
)

var (
	modUser32               = windows.NewLazySystemDLL("user32.dll")
	procSendInput           = modUser32.NewProc("SendInput")
	procLockWorkStation     = modUser32.NewProc("LockWorkStation")
	procExitWindowsEx       = modUser32.NewProc("ExitWindowsEx")
	procGetForegroundWindow = modUser32.NewProc("GetForegroundWindow")
	procGetWindowTextW      = modUser32.NewProc("GetWindowTextW")
)

const (
	inputKeyboard  = 1
	keyeventfKeyUp = 0x0002

	ewxLogoff        = 0x00000000
	ewxForce         = 0x00000004
	ewxForceIfHung   = 0x00000010
	reasonPlannedEWX = 0x80000000
)

// keyboardInput, amd64'te INPUT yapısının (40 bayt) klavye biçimidir.
type keyboardInput struct {
	typ   uint32
	_     uint32
	vk    uint16
	scan  uint16
	flags uint32
	time  uint32
	_     uint32
	extra uintptr
	_     [8]byte
}

// WindowsOps gerçek oturum işlemleridir.
type WindowsOps struct {
	audio *coreAudio
}

func NewWindowsOps() *WindowsOps { return &WindowsOps{audio: newCoreAudio()} }

func (o *WindowsOps) Close() { o.audio.close() }

func (o *WindowsOps) Lock() error {
	if r, _, e := procLockWorkStation.Call(); r == 0 {
		return fmt.Errorf("LockWorkStation: %w", e)
	}
	return nil
}

func (o *WindowsOps) Logoff(force bool) error {
	flags := uintptr(ewxLogoff | ewxForceIfHung)
	if force {
		flags = ewxLogoff | ewxForce
	}
	if r, _, e := procExitWindowsEx.Call(flags, reasonPlannedEWX); r == 0 {
		return fmt.Errorf("ExitWindowsEx: %w", e)
	}
	return nil
}

func (o *WindowsOps) Volume() (int, bool, error) {
	level, err := o.audio.scalar()
	if err != nil {
		return 0, false, err
	}
	muted, err := o.audio.muted()
	if err != nil {
		return 0, false, err
	}
	return int(math.Round(float64(level) * 100)), muted, nil
}

func (o *WindowsOps) SetVolume(v int) error { return o.audio.setScalar(float32(v) / 100) }

func (o *WindowsOps) SetMuted(m bool) error { return o.audio.setMuted(m) }

func (o *WindowsOps) MediaKey(vk uint16) error {
	in := [2]keyboardInput{{typ: inputKeyboard, vk: vk}, {typ: inputKeyboard, vk: vk, flags: keyeventfKeyUp}}
	r, _, e := procSendInput.Call(2, uintptr(unsafe.Pointer(&in[0])), unsafe.Sizeof(in[0]))
	if r != 2 {
		return fmt.Errorf("SendInput: %w", e)
	}
	return nil
}

func (o *WindowsOps) Keys(codes []string) error { return input.Combo(input.SendInputInjector{}, codes) }

// ActiveWindow ön plandaki pencerenin başlığıdır (yoksa "").
func (o *WindowsOps) ActiveWindow() string {
	hwnd, _, _ := procGetForegroundWindow.Call()
	if hwnd == 0 {
		return ""
	}
	buf := make([]uint16, 512)
	n, _, _ := procGetWindowTextW.Call(hwnd, uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf)))
	return windows.UTF16ToString(buf[:n])
}
