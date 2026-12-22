//go:build windows

package helper

import (
	"errors"
	"fmt"
	"math"
	"runtime"
	"sync"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	procUpdateLayeredWindow = modUser32.NewProc("UpdateLayeredWindow")
	procSetWindowPos        = modUser32.NewProc("SetWindowPos")
	procFindWindowW         = modUser32.NewProc("FindWindowW")
	procIsWindowVisible     = modUser32.NewProc("IsWindowVisible")
	procMonitorFromWindow   = modUser32.NewProc("MonitorFromWindow")
	procGetMonitorInfoW     = modUser32.NewProc("GetMonitorInfoW")
	procGetDC               = modUser32.NewProc("GetDC")
	procReleaseDC           = modUser32.NewProc("ReleaseDC")
	procCreateCompatibleDC  = modGdi32.NewProc("CreateCompatibleDC")
	procDeleteDC            = modGdi32.NewProc("DeleteDC")
	procCreateDIBSection    = modGdi32.NewProc("CreateDIBSection")
)

const (
	swpNoSize          = 0x0001
	swpNoMove          = 0x0002
	swpNoZOrder        = 0x0004
	swpNoActivate      = 0x0010
	swpShowWindow      = 0x0040
	swpHideWindow      = 0x0080
	swpAsyncWindowPos  = 0x4000
	ulwAlpha           = 0x2
	monitorDefaultNear = 2
)

// Pointer, sunum işaretçisidir: en üstte, tıklamayı geçiren, yumuşak kenarlı kırmızı nokta.
// Pencere ilk gösterimde açılır ve yardımcı kapanana dek yaşar.
type Pointer struct {
	once sync.Once
	hwnd uintptr
	size int
	err  error
}

type bitmapInfoHeader struct {
	size                   uint32
	width, height          int32
	planes, bits           uint16
	compression, sizeImage uint32
	xppm, yppm             int32
	used, important        uint32
}

type monitorInfo struct {
	size          uint32
	monitor, work rect
	flags         uint32
}

// laserPixels, ön çarpımlı BGRA nokta resmidir: dolu orta, dışa doğru sönen halka.
func laserPixels(size int) []byte {
	out := make([]byte, size*size*4)
	c := float64(size-1) / 2
	for y := range size {
		for x := range size {
			d := math.Hypot(float64(x)-c, float64(y)-c) / (float64(size) / 2)
			a := 0.0
			switch {
			case d <= 0.45:
				a = 0.95
			case d < 1:
				a = 0.6 * (1 - d) / 0.55
			}
			i := (y*size + x) * 4
			out[i] = byte(40 * a)
			out[i+1] = byte(30 * a)
			out[i+2] = byte(255 * a)
			out[i+3] = byte(255 * a)
		}
	}
	return out
}

func (p *Pointer) open() {
	ready := make(chan struct{})
	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		p.hwnd, p.size, p.err = createPointerWindow()
		close(ready)
		if p.err != nil {
			return
		}
		var m msg
		for {
			r, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
			if int32(r) <= 0 {
				return
			}
			procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
		}
	}()
	<-ready
}

func createPointerWindow() (uintptr, int, error) {
	dpi, _, _ := procGetDpiForSystem.Call()
	size := 44 * max(int(dpi), 96) / 96
	class, _ := windows.UTF16PtrFromString("Static") // hazır sınıf: kendi çizimi yok
	title, _ := windows.UTF16PtrFromString("Sunum işaretçisi")
	hwnd, _, err := procCreateWindowExW.Call(
		wsExTopmost|wsExToolWindow|wsExNoActivate|wsExLayered|wsExTransparent,
		uintptr(unsafe.Pointer(class)), uintptr(unsafe.Pointer(title)), wsPopup,
		0, 0, uintptr(size), uintptr(size), 0, 0, 0, 0)
	if hwnd == 0 {
		return 0, 0, fmt.Errorf("CreateWindowEx: %w", err)
	}
	if err := paintPointer(hwnd, size); err != nil {
		procDestroyWindow.Call(hwnd)
		return 0, 0, err
	}
	return hwnd, size, nil
}

func paintPointer(hwnd uintptr, size int) error {
	screen, _, _ := procGetDC.Call(0)
	defer procReleaseDC.Call(0, screen)
	dc, _, _ := procCreateCompatibleDC.Call(screen)
	defer procDeleteDC.Call(dc)
	bi := bitmapInfoHeader{width: int32(size), height: -int32(size), planes: 1, bits: 32}
	bi.size = uint32(unsafe.Sizeof(bi))
	var bits *byte
	bmp, _, err := procCreateDIBSection.Call(dc, uintptr(unsafe.Pointer(&bi)), 0, uintptr(unsafe.Pointer(&bits)), 0, 0)
	if bmp == 0 || bits == nil {
		return fmt.Errorf("CreateDIBSection: %w", err)
	}
	defer procDeleteObject.Call(bmp)
	copy(unsafe.Slice(bits, size*size*4), laserPixels(size))
	old, _, _ := procSelectObject.Call(dc, bmp)
	defer procSelectObject.Call(dc, old)
	extent := [2]int32{int32(size), int32(size)}
	var origin [2]int32
	blend := [4]byte{0, 0, 255, 1} // AC_SRC_OVER, 0, 255, AC_SRC_ALPHA
	r, _, err := procUpdateLayeredWindow.Call(hwnd, screen, 0, uintptr(unsafe.Pointer(&extent)), dc,
		uintptr(unsafe.Pointer(&origin)), 0, uintptr(unsafe.Pointer(&blend)), ulwAlpha)
	if r == 0 {
		return fmt.Errorf("UpdateLayeredWindow: %w", err)
	}
	return nil
}

// presentationMonitor, sunumun göründüğü ekrandır: PowerPoint gösteri penceresi varsa (sunucu
// görünümünde öndeki pencere konuşmacının ekranındadır) onunki, yoksa öndeki pencereninki.
func presentationMonitor() (rect, error) {
	class, _ := windows.UTF16PtrFromString("screenClass")
	hwnd, _, _ := procFindWindowW.Call(uintptr(unsafe.Pointer(class)), 0)
	if hwnd != 0 {
		if v, _, _ := procIsWindowVisible.Call(hwnd); v == 0 {
			hwnd = 0
		}
	}
	if hwnd == 0 {
		hwnd, _, _ = procGetForegroundWindow.Call()
	}
	mon, _, _ := procMonitorFromWindow.Call(hwnd, monitorDefaultNear)
	mi := monitorInfo{}
	mi.size = uint32(unsafe.Sizeof(mi))
	if r, _, _ := procGetMonitorInfoW.Call(mon, uintptr(unsafe.Pointer(&mi))); r == 0 {
		return rect{}, errors.New("helper: ekran bilgisi alınamadı")
	}
	return mi.monitor, nil
}

// ShowPointer noktayı gösterir ya da taşır.
func (p *Pointer) ShowPointer(x, y float64) error {
	p.once.Do(p.open)
	if p.err != nil {
		return p.err
	}
	m, err := presentationMonitor()
	if err != nil {
		return err
	}
	px := int(m.left) + int(x*float64(m.right-m.left-1)) - p.size/2
	py := int(m.top) + int(y*float64(m.bottom-m.top-1)) - p.size/2
	const topmost = ^uintptr(0) // HWND_TOPMOST
	if r, _, err := procSetWindowPos.Call(p.hwnd, topmost, uintptr(px), uintptr(py), 0, 0,
		swpNoSize|swpNoActivate|swpShowWindow|swpAsyncWindowPos); r == 0 {
		return fmt.Errorf("SetWindowPos: %w", err)
	}
	return nil
}

// HidePointer noktayı gizler.
func (p *Pointer) HidePointer() error {
	if p.hwnd != 0 {
		procSetWindowPos.Call(p.hwnd, 0, 0, 0, 0, 0, swpNoSize|swpNoMove|swpNoZOrder|swpNoActivate|swpHideWindow|swpAsyncWindowPos)
	}
	return nil
}
