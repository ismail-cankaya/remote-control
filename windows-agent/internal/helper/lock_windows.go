//go:build windows

package helper

import (
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	modWtsapi32                     = windows.NewLazySystemDLL("wtsapi32.dll")
	procWTSQuerySessionInformationW = modWtsapi32.NewProc("WTSQuerySessionInformationW")
)

const (
	wtsCurrentSession       = 0xFFFFFFFF
	wtsSessionInfoEx        = 25
	wtsSessionStateUnlocked = 1
)

// wtsInfoEx, WTSINFOEXW'nin başıdır (düzey 1).
type wtsInfoEx struct {
	level   uint32
	_       uint32 // birlik 8 bayta hizalıdır
	session uint32
	state   int32
	flags   int32
}

// SessionLocked, bu oturumun kilitli olduğunu söyler; okunamıyorsa kilitli sayılır.
func SessionLocked() bool {
	var buf unsafe.Pointer
	var n uint32
	r, _, _ := procWTSQuerySessionInformationW.Call(0, wtsCurrentSession, wtsSessionInfoEx,
		uintptr(unsafe.Pointer(&buf)), uintptr(unsafe.Pointer(&n)))
	if r == 0 || buf == nil {
		return true
	}
	defer windows.WTSFreeMemory(uintptr(buf))
	if uintptr(n) < unsafe.Sizeof(wtsInfoEx{}) {
		return true
	}
	info := (*wtsInfoEx)(buf)
	return info.level != 1 || info.flags != wtsSessionStateUnlocked
}
