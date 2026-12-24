//go:build windows

package helper

import (
	"errors"
	"math"
	"runtime"
	"sync"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
)

var (
	iidIAudioMeterInformation = mustGUID("{C02216F6-8C67-4B5B-9D00-D008E73E0064}")

	procGetLastInputInfo      = modUser32.NewProc("GetLastInputInfo")
	procSystemParametersInfoW = modUser32.NewProc("SystemParametersInfoW")
	procSetTimer              = modUser32.NewProc("SetTimer")
	procGetTickCount          = windows.NewLazySystemDLL("kernel32.dll").NewProc("GetTickCount")
)

const (
	meterGetPeakValue = 3
	// soundFloor'dan düşük tepe değeri sessizlik sayılır.
	soundFloor = 0.0001

	wmTimer        = 0x0113
	spiGetWorkArea = 0x0030
	dtWordBreak    = 0x10
	dtNoPrefix     = 0x800
	noticeTimer    = 1
)

// WindowsBalance, [BalanceOps]'un Windows uygulamasıdır.
type WindowsBalance struct {
	Ops *WindowsOps
	*WindowsApps

	mu          sync.Mutex
	hwnd        uintptr
	title, body string
	show        time.Duration
	ask, asked  int64 // düğmenin kuralı, basılan kural
	button      rect
}

func (b *WindowsBalance) Idle() time.Duration {
	info := struct{ size, tick uint32 }{size: 8}
	if r, _, _ := procGetLastInputInfo.Call(uintptr(unsafe.Pointer(&info))); r == 0 {
		return 0
	}
	now, _, _ := procGetTickCount.Call()
	return time.Duration(uint32(now)-info.tick) * time.Millisecond // 49 günde bir başa döner; fark doğrudur
}

func (b *WindowsBalance) Sound() bool {
	var bits uint32
	err := b.Ops.audio.with(&iidIAudioMeterInformation, func(m *comObj) error {
		return m.call(meterGetPeakValue, uintptr(unsafe.Pointer(&bits)))
	})
	return err == nil && math.Float32frombits(bits) > soundFloor
}

var (
	noticeOnce  sync.Once
	noticeClass *uint16
	noticeErr   error
	noticeOwner *WindowsBalance // süreçte tek uyarı penceresi vardır
)

// ShowNotice sağ altta her zaman üstte duran bir pencere açar; Rahatsız Etmeyin onu gizlemez.
// Tıklanınca ya da süresi dolunca kapanır.
func (b *WindowsBalance) ShowNotice(title, body string, ask int64, d time.Duration) error {
	noticeOnce.Do(func() {
		noticeClass, _ = windows.UTF16PtrFromString("RemoteControlBalanceNotice")
		wc := wndClassEx{wndProc: windows.NewCallback(noticeWndProc), className: noticeClass}
		wc.size = uint32(unsafe.Sizeof(wc))
		if r, _, err := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc))); r == 0 {
			noticeErr = err
		}
		noticeOwner = b
	})
	if noticeErr != nil {
		return noticeErr
	}
	b.mu.Lock()
	b.title, b.body, b.ask, b.show = title, body, ask, d
	hwnd := b.hwnd
	b.mu.Unlock()
	if hwnd != 0 && sendIndicator(hwnd, wmLayout) {
		return nil
	}
	ready := make(chan error, 1)
	go b.window(ready)
	return <-ready
}

// Asked, lang.T("Ek süre iste", "Ask for more time") düğmesine basılan kuraldır; bir kez verilir.
func (b *WindowsBalance) Asked() int64 {
	b.mu.Lock()
	defer b.mu.Unlock()
	id := b.asked
	b.asked = 0
	return id
}

// press: düğmedeyse isteği alır ve uyarıyı değiştirir; pencere açık kalır.
func (b *WindowsBalance) press(lp uintptr) bool {
	x, y := int32(int16(lp)), int32(int16(lp>>16))
	b.mu.Lock()
	defer b.mu.Unlock()
	r := b.button
	if b.ask == 0 || x < r.left || x >= r.right || y < r.top || y >= r.bottom {
		return false
	}
	b.asked, b.ask = b.ask, 0
	b.title, b.body, b.show = lang.T("Ek süre isteniyor", "Asking for more time"), lang.T("Yanıt gelince burada yazacak.", "The answer will appear here."), 8*time.Second
	return true
}

func (b *WindowsBalance) window(ready chan<- error) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	title, _ := windows.UTF16PtrFromString(lang.T("Süre uyarısı", "Time notice"))
	hwnd, _, err := procCreateWindowExW.Call(wsExTopmost|wsExToolWindow|wsExNoActivate|wsExLayered,
		uintptr(unsafe.Pointer(noticeClass)), uintptr(unsafe.Pointer(title)), wsPopup, 0, 0, 0, 0, 0, 0, 0, 0)
	if hwnd == 0 {
		ready <- errors.Join(errors.New("uyarı penceresi açılamadı"), err)
		return
	}
	b.mu.Lock()
	b.hwnd = hwnd
	b.mu.Unlock()
	procSetLayeredWindowAttributes.Call(hwnd, 0, 245, lwaAlpha)
	b.layout(hwnd)
	procShowWindow.Call(hwnd, swShowNoActivate)
	ready <- nil
	var m msg
	for {
		r, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(r) <= 0 {
			return
		}
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
}

func noticeFont(size, weight int) uintptr {
	face, _ := windows.UTF16PtrFromString("Segoe UI")
	f, _, _ := procCreateFontW.Call(uintptr(-size), 0, 0, 0, uintptr(weight), 0, 0, 0, 1, 0, 0, 5, 0, uintptr(unsafe.Pointer(face)))
	return f
}

// draw metni w genişliğine yazar ve yüksekliği döner; paint=false yalnız ölçer.
func (b *WindowsBalance) draw(hdc uintptr, w int, paint bool) int {
	scale := dpiScale()
	pad, y := scale(16), scale(14)
	b.mu.Lock()
	title, body, ask := b.title, b.body, b.ask
	b.mu.Unlock()
	for i, s := range []string{title, body} {
		size, weight := scale(17), 600
		if i == 1 {
			size, weight = scale(15), 400
		}
		font := noticeFont(size, weight)
		old, _, _ := procSelectObject.Call(hdc, font)
		t, _ := windows.UTF16FromString(s)
		rc := rect{int32(pad), int32(y), int32(w - pad), int32(y)}
		text := func(flags uintptr) {
			procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&t[0])), uintptr(len(t)-1), uintptr(unsafe.Pointer(&rc)), flags|dtWordBreak|dtNoPrefix)
		}
		text(dtCalcRect)
		if paint {
			text(0)
		}
		procSelectObject.Call(hdc, old)
		procDeleteObject.Call(font)
		y = int(rc.bottom) + scale(6)
	}
	if ask != 0 {
		r := rect{int32(pad), int32(y + scale(6)), int32(pad + scale(150)), int32(y + scale(42))}
		b.mu.Lock()
		b.button = r
		b.mu.Unlock()
		if paint {
			drawButton(hdc, r, lang.T("Ek süre iste", "Ask for more time"), scale(15), scale(12), scale(1), shadeFocus)
		}
		y = int(r.bottom) + scale(6)
	}
	return y + scale(8)
}

func (b *WindowsBalance) layout(hwnd uintptr) {
	scale := dpiScale()
	var area rect
	procSystemParametersInfoW.Call(spiGetWorkArea, 0, uintptr(unsafe.Pointer(&area)), 0)
	w := min(scale(380), int(area.right-area.left))
	hdc, _, _ := procGetDC.Call(hwnd)
	h := b.draw(hdc, w, false)
	procReleaseDC.Call(hwnd, hdc)
	procSetWindowPos.Call(hwnd, hwndTopmost, uintptr(int(area.right)-w-scale(12)), uintptr(int(area.bottom)-h-scale(12)), uintptr(w), uintptr(h), swpNoActivate)
	procInvalidateRect.Call(hwnd, 0, 1)
	b.mu.Lock()
	show := b.show
	b.mu.Unlock()
	procSetTimer.Call(hwnd, noticeTimer, uintptr(show.Milliseconds()), 0)
}

func noticeWndProc(hwnd, m, wp, lp uintptr) uintptr {
	b := noticeOwner
	switch uint32(m) {
	case wmPaint:
		var ps paintStruct
		hdc, _, _ := procBeginPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		var rc rect
		procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&rc)))
		brush, _, _ := procCreateSolidBrush.Call(0x00201A16)
		procFillRect.Call(hdc, uintptr(unsafe.Pointer(&rc)), brush)
		procDeleteObject.Call(brush)
		procSetTextColor.Call(hdc, 0x00FFFFFF)
		procSetBkMode.Call(hdc, bkTransparent)
		b.draw(hdc, int(rc.right), true)
		procEndPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		return 0
	case wmLayout, wmDisplayChange:
		b.layout(hwnd)
		return 0
	case wmMouseActivate:
		return maNoActivate
	case wmLButtonUp, wmTimer, wmClose:
		if uint32(m) == wmLButtonUp && b.press(lp) {
			b.layout(hwnd)
			return 0
		}
		procDestroyWindow.Call(hwnd)
		return 0
	case wmDestroy:
		b.mu.Lock()
		b.hwnd = 0
		b.mu.Unlock()
		procPostQuitMessage.Call(0)
		return 0
	}
	r, _, _ := procDefWindowProcW.Call(hwnd, m, wp, lp)
	return r
}
