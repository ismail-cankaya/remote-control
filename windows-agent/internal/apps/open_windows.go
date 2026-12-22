//go:build windows

package apps

import (
	"errors"
	"os"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/shellcom"
)

var (
	procShellExecuteExW = shell32.NewProc("ShellExecuteExW")

	// ErrDenied: Windows ya da PC başındaki kullanıcı açmayı reddetti.
	ErrDenied = errors.New("açma reddedildi")
	// ErrBusy: önceki açma istekleri hâlâ sürüyor.
	ErrBusy = errors.New("açma istekleri sürüyor")

	openSlots = make(chan struct{}, 4)
)

// openWait, açma sonucunun beklendiği süredir. Yönetici onayı sorulan uygulamada çağrı PC'de
// yanıt verilene dek döner; o durumda istek verilmiş sayılır.
const openWait = 2 * time.Second

type shellExecuteInfo struct {
	cbSize       uint32
	fMask        uint32
	hwnd         uintptr
	lpVerb       *uint16
	lpFile       *uint16
	lpParameters *uint16
	lpDirectory  *uint16
	nShow        int32
	hInstApp     uintptr
	lpIDList     uintptr
	lpClass      *uint16
	hkeyClass    uintptr
	dwHotKey     uint32
	hIcon        uintptr
	hProcess     uintptr
}

// Open uygulamayı oturumdaki kullanıcının normal hakkıyla açar. a yalnız katalogdan gelir;
// argüman verilmez.
func Open(a App) error {
	file, err := windows.UTF16PtrFromString(a.Open)
	if err != nil {
		return err
	}
	select {
	case openSlots <- struct{}{}:
	default:
		return ErrBusy
	}
	done := make(chan error, 1)
	go func() {
		defer func() { <-openSlots }()
		var err error
		shellcom.RunSTA(func() { err = shellExecute(file) })
		done <- err
	}()
	select {
	case err := <-done:
		return err
	case <-time.After(openWait):
		return nil
	}
}

func shellExecute(file *uint16) error {
	const (
		seeMaskNoAsync = 0x100
		seeMaskNoUI    = 0x400
		swShowNormal   = 1
	)
	info := shellExecuteInfo{fMask: seeMaskNoAsync | seeMaskNoUI, lpFile: file, nShow: swShowNormal}
	// Verilmezse uygulama ajanın kurulum klasöründe çalışır ve onu kilitler.
	if home, err := os.UserHomeDir(); err == nil {
		info.lpDirectory, _ = windows.UTF16PtrFromString(home)
	}
	shellcom.AllowForeground() // uygulama önde açılsın
	info.cbSize = uint32(unsafe.Sizeof(info))
	r, _, err := procShellExecuteExW.Call(uintptr(unsafe.Pointer(&info)))
	if r != 0 {
		return nil
	}
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) || errors.Is(err, windows.ERROR_CANCELLED) {
		return ErrDenied
	}
	return err
}
