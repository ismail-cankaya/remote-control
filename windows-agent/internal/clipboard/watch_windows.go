//go:build windows

package clipboard

import (
	"context"
	"fmt"
	"runtime"
	"unsafe"

	"golang.org/x/sys/windows"
)

const (
	wmClose           = 0x0010
	wmClipboardUpdate = 0x031D
)

var (
	procAddClipboardFormatListener    = user32.NewProc("AddClipboardFormatListener")
	procRemoveClipboardFormatListener = user32.NewProc("RemoveClipboardFormatListener")
	procGetMessage                    = user32.NewProc("GetMessageW")
	procDispatchMessage               = user32.NewProc("DispatchMessageW")
	procPostMessage                   = user32.NewProc("PostMessageW")
)

type winMsg struct {
	hwnd    uintptr
	message uint32
	wparam  uintptr
	lparam  uintptr
	time    uint32
	x, y    int32
	private uint32
}

// Watch pano değiştikçe c'yi işaretler; ctx bitince döner. İçeriği okumaz, yalnız biçim
// adlarına bakar.
func Watch(ctx context.Context, c *Changes) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	class, _ := windows.UTF16PtrFromString("STATIC")
	hwnd, _, err := procCreateWindowEx.Call(0, uintptr(unsafe.Pointer(class)), 0, 0, 0, 0, 0, 0, hwndMessage, 0, 0, 0)
	if hwnd == 0 {
		return fmt.Errorf("pano izleme penceresi: %w", err)
	}
	defer procDestroyWindow.Call(hwnd)
	if r, _, err := procAddClipboardFormatListener.Call(hwnd); r == 0 {
		return fmt.Errorf("AddClipboardFormatListener: %w", err)
	}
	defer procRemoveClipboardFormatListener.Call(hwnd)
	stop := context.AfterFunc(ctx, func() { procPostMessage.Call(hwnd, wmClose, 0, 0) })
	defer stop()
	var m winMsg
	for {
		r, _, err := procGetMessage.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(r) <= 0 {
			return fmt.Errorf("pano izleme: %w", err)
		}
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if m.message == wmClipboardUpdate {
			own, text := available(format(fmtOwn)), available(cfUnicodeText)
			if !own && !text && (available(format(fmtPNG)) || available(cfDIB)) {
				c.MarkImage()
			} else {
				c.Mark(text && !own)
			}
			continue
		}
		procDispatchMessage.Call(uintptr(unsafe.Pointer(&m)))
	}
}
