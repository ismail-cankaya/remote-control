//go:build windows

package helper

import (
	"runtime"
	"sync"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/screenhelper"
)

// Ekran yayını göstergesi: ekranın üst ortasında, her zaman üstte, odak almayan, tıklamayı
// geçiren, yarı saydam koyu şerit (Faz 5, ADR-0028: kullanıcı izlendiğini görür).

var (
	modGdi32                       = windows.NewLazySystemDLL("gdi32.dll")
	procRegisterClassExW           = modUser32.NewProc("RegisterClassExW")
	procCreateWindowExW            = modUser32.NewProc("CreateWindowExW")
	procDefWindowProcW             = modUser32.NewProc("DefWindowProcW")
	procDestroyWindow              = modUser32.NewProc("DestroyWindow")
	procShowWindow                 = modUser32.NewProc("ShowWindow")
	procGetMessageW                = modUser32.NewProc("GetMessageW")
	procTranslateMessage           = modUser32.NewProc("TranslateMessage")
	procDispatchMessageW           = modUser32.NewProc("DispatchMessageW")
	procPostMessageW               = modUser32.NewProc("PostMessageW")
	procPostQuitMessage            = modUser32.NewProc("PostQuitMessage")
	procBeginPaint                 = modUser32.NewProc("BeginPaint")
	procEndPaint                   = modUser32.NewProc("EndPaint")
	procFillRect                   = modUser32.NewProc("FillRect")
	procDrawTextW                  = modUser32.NewProc("DrawTextW")
	procGetClientRect              = modUser32.NewProc("GetClientRect")
	procInvalidateRect             = modUser32.NewProc("InvalidateRect")
	procSetLayeredWindowAttributes = modUser32.NewProc("SetLayeredWindowAttributes")
	procGetSystemMetrics           = modUser32.NewProc("GetSystemMetrics")
	procGetDpiForSystem            = modUser32.NewProc("GetDpiForSystem")
	procCreateSolidBrush           = modGdi32.NewProc("CreateSolidBrush")
	procCreateFontW                = modGdi32.NewProc("CreateFontW")
	procSelectObject               = modGdi32.NewProc("SelectObject")
	procSetTextColor               = modGdi32.NewProc("SetTextColor")
	procSetBkMode                  = modGdi32.NewProc("SetBkMode")
	procDeleteObject               = modGdi32.NewProc("DeleteObject")
)

const (
	wsPopup          = 0x80000000
	wsExTopmost      = 0x00000008
	wsExToolWindow   = 0x00000080
	wsExNoActivate   = 0x08000000
	wsExLayered      = 0x00080000
	wsExTransparent  = 0x00000020
	swShowNoActivate = 4
	wmDestroy        = 0x0002
	wmPaint          = 0x000F
	wmClose          = 0x0010
	lwaAlpha         = 0x2
	smCxScreen       = 0
	dtCenter         = 0x1
	dtVCenter        = 0x4
	dtSingleLine     = 0x20
	bkTransparent    = 1
)

type wndClassEx struct {
	size       uint32
	style      uint32
	wndProc    uintptr
	clsExtra   int32
	wndExtra   int32
	instance   windows.Handle
	icon       windows.Handle
	cursor     windows.Handle
	background windows.Handle
	menuName   *uint16
	className  *uint16
	iconSm     windows.Handle
}

type msg struct {
	hwnd    uintptr
	message uint32
	wParam  uintptr
	lParam  uintptr
	time    uint32
	pt      [2]int32
	private uint32
}

type rect struct{ left, top, right, bottom int32 }

type paintStruct struct {
	hdc       uintptr
	erase     int32
	paint     rect
	restore   int32
	incUpdate int32
	reserved  [32]byte
}

type indicator struct {
	mu    sync.Mutex
	hwnd  uintptr
	text  string
	note  indicatorNote
	font  uintptr
	brush uintptr
}

var (
	ind          indicator
	indClassOnce sync.Once
	indClass     *uint16
	indClassErr  error
)

// indicatorNote göstergenin nedenleridir: ekran izleniyor, ses dinleniyor.
type indicatorNote struct {
	screen, audio             bool
	screenViewer, audioViewer string
}

func (n indicatorNote) text() string {
	with := func(s, viewer string) string {
		if viewer == "" {
			return s
		}
		return s + " — " + viewer
	}
	switch {
	case n.screen && n.audio && n.screenViewer == n.audioViewer:
		return with("● Ekranınız izleniyor, ses dinleniyor", n.screenViewer)
	case n.screen && n.audio:
		return "● Ekranınız uzaktan izleniyor, ses dinleniyor"
	case n.audio:
		return with("● Bilgisayarın sesi dinleniyor", n.audioViewer)
	}
	return with("● Ekranınız uzaktan izleniyor", n.screenViewer)
}

func indWndProc(hwnd, m, wp, lp uintptr) uintptr {
	switch uint32(m) {
	case wmPaint:
		var ps paintStruct
		hdc, _, _ := procBeginPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		var rc rect
		procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&rc)))
		ind.mu.Lock()
		text, font, brush := ind.text, ind.font, ind.brush
		ind.mu.Unlock()
		procFillRect.Call(hdc, uintptr(unsafe.Pointer(&rc)), brush)
		if font != 0 {
			procSelectObject.Call(hdc, font)
		}
		procSetTextColor.Call(hdc, 0x00FFFFFF)
		procSetBkMode.Call(hdc, bkTransparent)
		t, _ := windows.UTF16FromString(text)
		procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&t[0])), uintptr(len(t)-1), uintptr(unsafe.Pointer(&rc)), dtCenter|dtVCenter|dtSingleLine)
		procEndPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		return 0
	case wmClose:
		procDestroyWindow.Call(hwnd)
		return 0
	case wmDestroy:
		procPostQuitMessage.Call(0)
		return 0
	}
	r, _, _ := procDefWindowProcW.Call(hwnd, m, wp, lp)
	return r
}

func registerIndicatorClass() error {
	indClassOnce.Do(func() {
		indClass, _ = windows.UTF16PtrFromString("RemoteControlScreenIndicator")
		wc := wndClassEx{wndProc: windows.NewCallback(indWndProc), className: indClass}
		wc.size = uint32(unsafe.Sizeof(wc))
		if r, _, err := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc))); r == 0 {
			indClassErr = err
		}
	})
	return indClassErr
}

// ScreenIndicator ekran izleme göstergesini açar (varsa metnini günceller) ya da kapatır.
func (o *WindowsOps) ScreenIndicator(active bool, viewer string) error {
	return updateIndicator(func(n *indicatorNote) { n.screen, n.screenViewer = active, viewer })
}

// AudioIndicator ses dinleme göstergesini açar ya da kapatır.
func (o *WindowsOps) AudioIndicator(active bool, viewer string) error {
	return updateIndicator(func(n *indicatorNote) { n.audio, n.audioViewer = active, viewer })
}

// indUpdate iki kaynağın aynı anda iki pencere açmasını önler.
var indUpdate sync.Mutex

func updateIndicator(change func(*indicatorNote)) error {
	indUpdate.Lock()
	defer indUpdate.Unlock()
	ind.mu.Lock()
	change(&ind.note)
	active := ind.note.screen || ind.note.audio
	hwnd := ind.hwnd
	ind.text = ind.note.text()
	ind.mu.Unlock()
	if !active {
		if hwnd != 0 {
			procPostMessageW.Call(hwnd, wmClose, 0, 0)
		}
		return nil
	}
	if hwnd != 0 {
		procInvalidateRect.Call(hwnd, 0, 1)
		return nil
	}
	if err := registerIndicatorClass(); err != nil {
		return err
	}
	ready := make(chan error, 1)
	go runIndicator(ready)
	return <-ready
}

// runIndicator pencereyi kendi kilitli iş parçacığında oluşturur ve mesaj döngüsünü işletir.
func runIndicator(ready chan<- error) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	dpi, _, _ := procGetDpiForSystem.Call()
	if dpi == 0 {
		dpi = 96
	}
	scale := func(v int) int { return v * int(dpi) / 96 }
	sw, _, _ := procGetSystemMetrics.Call(smCxScreen)
	w, h := scale(460), scale(34)
	x := (int(sw) - w) / 2
	brush, _, _ := procCreateSolidBrush.Call(0x00201A16) // koyu (BGR)
	face, _ := windows.UTF16PtrFromString("Segoe UI")
	height := -scale(15)
	font, _, _ := procCreateFontW.Call(uintptr(height), 0, 0, 0, 600, 0, 0, 0, 1, 0, 0, 5, 0, uintptr(unsafe.Pointer(face)))
	title, _ := windows.UTF16PtrFromString("Ekran paylaşımı")
	hwnd, _, err := procCreateWindowExW.Call(
		wsExTopmost|wsExToolWindow|wsExNoActivate|wsExLayered|wsExTransparent,
		uintptr(unsafe.Pointer(indClass)), uintptr(unsafe.Pointer(title)), wsPopup,
		uintptr(x), 0, uintptr(w), uintptr(h), 0, 0, 0, 0)
	if hwnd == 0 {
		ready <- err
		return
	}
	ind.mu.Lock()
	ind.hwnd, ind.font, ind.brush = hwnd, font, brush
	ind.mu.Unlock()
	procSetLayeredWindowAttributes.Call(hwnd, 0, 215, lwaAlpha)
	procShowWindow.Call(hwnd, swShowNoActivate)
	ready <- nil

	var m msg
	for {
		r, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(r) <= 0 {
			break
		}
		procTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
	ind.mu.Lock()
	if ind.hwnd == hwnd {
		ind.hwnd = 0
	}
	ind.mu.Unlock()
	procDeleteObject.Call(font)
	procDeleteObject.Call(brush)
}

// Monitors, DXGI çıkış listesidir (yayın yokken screen.monitors).
func (o *WindowsOps) Monitors() (any, error) { return screenhelper.DXGIMonitors() }
