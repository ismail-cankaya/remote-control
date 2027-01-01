//go:build windows

package helper

import (
	"errors"
	"fmt"
	"runtime"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/screenhelper"
)

// Ekran yayını göstergesi: ekranın üst ortasında, her zaman üstte, odak almayan, tıklamayı
// geçiren, yarı saydam koyu şerit (Faz 5, ADR-0028: kullanıcı izlendiğini görür). Görüşmede
// (ADR-0067) şeridin sağına tıklanabilen bir Bitir düğmesi eklenir; "göstergeyi gizle" ayarı
// görüşmenin nedenini kaldırmaz.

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
	procSendMessageTimeoutW        = modUser32.NewProc("SendMessageTimeoutW")
	procLoadCursorW                = modUser32.NewProc("LoadCursorW")
	procSetCursor                  = modUser32.NewProc("SetCursor")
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
	dtCalcRect       = 0x400
	bkTransparent    = 1

	wmSetCursor     = 0x0020
	wmMouseActivate = 0x0021
	wmDisplayChange = 0x007E
	wmLButtonUp     = 0x0202
	wmLayout        = 0x8002 // WM_APP + 2: metin ya da nedenler değişti
	maNoActivate    = 3
	smtoAbortIfHung = 0x2
	idcHand         = 32649
	hwndTopmost     = ^uintptr(0)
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
	end   uintptr // Bitir düğmesi; yalnız görüşmede
	text  string
	note  indicatorNote
	font  uintptr
	brush uintptr
	red   uintptr

	endPressed atomic.Bool
}

var (
	ind          indicator
	indClassOnce sync.Once
	indClass     *uint16
	indClassErr  error
)

// indicatorNote göstergenin nedenleridir: ekran izleniyor, ses dinleniyor, görüşme sürüyor.
type indicatorNote struct {
	screen, audio             bool
	recording                 bool // izleyen ekranı kaydediyor (ADR-0096)
	screenViewer, audioViewer string

	call      bool
	callName  string
	callMedia []string
	// callIn ortamların açılmasına kalan saniyedir (ADR-0116). callComing doluysa görüşme sürüyor
	// ve onlar ekleniyor.
	callIn     int
	callComing []string
}

func (n indicatorNote) active() bool { return n.screen || n.audio || n.call }

func (n indicatorNote) callText() string {
	mic, cam := slices.Contains(n.callMedia, "pcMic"), slices.Contains(n.callMedia, "pcCam")
	first := lang.T("Görüşme sürüyor", "Call in progress")
	switch {
	case mic && cam:
		first = lang.T("Kamera ve mikrofon açık", "Camera and microphone are on")
	case cam:
		first = lang.T("Kamera açık", "Camera is on")
	case mic:
		first = lang.T("Mikrofon açık", "Microphone is on")
	}
	parts := []string{first}
	switch {
	case n.callIn > 0 && len(n.callComing) > 0:
		parts = append(parts, n.addText())
	case n.callIn > 0:
		parts[0] = n.startText(mic, cam)
	}
	if n.screen {
		p := n.screenVerb()
		if n.screenViewer != "" && n.screenViewer != n.callName {
			p += " (" + n.screenViewer + ")"
		}
		parts = append(parts, p)
	}
	if n.audio {
		parts = append(parts, lang.T("ses dinleniyor", "sound is being heard"))
	}
	s := "● " + strings.Join(parts, ", ")
	if n.callName != "" {
		s += " — " + n.callName
	}
	return s
}

// startText geri sayımın yazısıdır; hangi ortamın açılacağını söyler.
func (n indicatorNote) startText(mic, cam bool) string {
	s := fmt.Sprintf(lang.T("Görüşme %d saniye sonra başlıyor", "Call starts in %d seconds"), n.callIn)
	switch {
	case mic && cam:
		s += lang.T(", kamera ve mikrofon açılacak", ", camera and microphone will turn on")
	case cam:
		s += lang.T(", kamera açılacak", ", camera will turn on")
	case mic:
		s += lang.T(", mikrofon açılacak", ", microphone will turn on")
	}
	return s
}

// addText süren görüşmeye birazdan eklenecek ortamdır.
func (n indicatorNote) addText() string {
	mic, cam := slices.Contains(n.callComing, "pcMic"), slices.Contains(n.callComing, "pcCam")
	what := lang.T("karşının sesi gelecek", "the other side's sound will turn on")
	switch {
	case mic && cam:
		what = lang.T("kamera ve mikrofon açılacak", "camera and microphone will turn on")
	case cam:
		what = lang.T("kamera açılacak", "camera will turn on")
	case mic:
		what = lang.T("mikrofon açılacak", "microphone will turn on")
	case slices.Contains(n.callComing, "adminCam"):
		what = lang.T("karşının görüntüsü gelecek", "the other side's video will turn on")
	}
	return fmt.Sprintf(lang.T("%d saniye sonra %s", "in %d seconds %s"), n.callIn, what)
}

func (n indicatorNote) screenVerb() string {
	if n.recording {
		return lang.T("ekranınız kaydediliyor", "your screen is being recorded")
	}
	return lang.T("ekranınız izleniyor", "your screen is being viewed")
}

func (n indicatorNote) text() string {
	with := func(s, viewer string) string {
		if viewer == "" {
			return s
		}
		return s + " — " + viewer
	}
	switch {
	case n.call:
		return n.callText()
	case n.recording && n.audio:
		return with(lang.T("● Ekranınız KAYDEDİLİYOR, ses dinleniyor", "● Your screen is being RECORDED, sound is being heard"), n.screenViewer)
	case n.recording:
		return with(lang.T("● Ekranınız KAYDEDİLİYOR", "● Your screen is being RECORDED"), n.screenViewer)
	case n.screen && n.audio && n.screenViewer == n.audioViewer:
		return with(lang.T("● Ekranınız izleniyor, ses dinleniyor", "● Your screen is being viewed, sound is being heard"), n.screenViewer)
	case n.screen && n.audio:
		return lang.T("● Ekranınız uzaktan izleniyor, ses dinleniyor", "● Your screen is being viewed remotely, sound is being heard")
	case n.audio:
		return with(lang.T("● Bilgisayarın sesi dinleniyor", "● The computer's sound is being heard"), n.audioViewer)
	}
	return with(lang.T("● Ekranınız uzaktan izleniyor", "● Your screen is being viewed remotely"), n.screenViewer)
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
		if hwnd == ind.end {
			text, brush = lang.T("Bitir", "End"), ind.red
		}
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
	case wmLayout, wmDisplayChange:
		if hwnd == ind.strip() {
			layoutIndicator(hwnd)
		}
		return 0
	case wmMouseActivate:
		return maNoActivate
	case wmSetCursor:
		cursor, _, _ := procLoadCursorW.Call(0, idcHand)
		procSetCursor.Call(cursor)
		return 1
	case wmLButtonUp: // şerit tıklamayı geçirir; buraya yalnız düğme düşer
		ind.endPressed.Store(true)
		return 0
	case wmClose:
		if hwnd == ind.strip() {
			procDestroyWindow.Call(hwnd)
		}
		return 0
	case wmDestroy:
		ind.mu.Lock()
		strip, end := hwnd == ind.hwnd, ind.end
		if strip {
			ind.hwnd, ind.end = 0, 0
		} else if hwnd == ind.end {
			ind.end = 0
		}
		ind.mu.Unlock()
		if strip {
			if end != 0 {
				procDestroyWindow.Call(end)
			}
			procPostQuitMessage.Call(0)
		}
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
func (o *WindowsOps) ScreenIndicator(active, recording bool, viewer string) error {
	return updateIndicator(func(n *indicatorNote) { n.screen, n.recording, n.screenViewer = active, active && recording, viewer })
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
	was := ind.note.call
	change(&ind.note)
	active, call := ind.note.active(), ind.note.call
	hwnd := ind.hwnd
	ind.text = ind.note.text()
	ind.mu.Unlock()
	if call && !was {
		ind.endPressed.Store(false)
	}
	if !active {
		if hwnd != 0 {
			// Beklenir: hemen ardından gelen açma isteği kapanan pencereyi açık sanmasın.
			sendIndicator(hwnd, wmClose)
		}
		return nil
	}
	if hwnd != 0 {
		sendIndicator(hwnd, wmLayout)
	} else {
		if err := registerIndicatorClass(); err != nil {
			return err
		}
		ready := make(chan error, 1)
		go runIndicator(ready)
		if err := <-ready; err != nil {
			return err
		}
	}
	if call && !callShown() {
		return errors.New("görüşme göstergesi ekranda değil")
	}
	return nil
}

func (i *indicator) strip() uintptr {
	i.mu.Lock()
	defer i.mu.Unlock()
	return i.hwnd
}

// sendIndicator pencerenin iletiyi işlemesini bekler; yanıt vermiyorsa false.
func sendIndicator(hwnd uintptr, m uint32) bool {
	var res uintptr
	r, _, _ := procSendMessageTimeoutW.Call(hwnd, uintptr(m), 0, 0, smtoAbortIfHung, 2000, uintptr(unsafe.Pointer(&res)))
	return r != 0
}

// callShown: görüşme şeridi ve Bitir düğmesi görünür ve pencere iletileri işliyor.
func callShown() bool {
	ind.mu.Lock()
	strip, end, call := ind.hwnd, ind.end, ind.note.call
	ind.mu.Unlock()
	if !call || strip == 0 || end == 0 {
		return false
	}
	for _, w := range []uintptr{strip, end} {
		if v, _, _ := procIsWindowVisible.Call(w); v == 0 {
			return false
		}
	}
	return sendIndicator(strip, 0) // WM_NULL
}

func dpiScale() func(int) int {
	dpi, _, _ := procGetDpiForSystem.Call()
	if dpi == 0 {
		dpi = 96
	}
	return func(v int) int { return v * int(dpi) / 96 }
}

// layoutIndicator şeridi metne göre yerleştirir, düğmeyi açar ya da kapatır. Pencerenin iş
// parçacığında çalışır.
func layoutIndicator(hwnd uintptr) {
	ind.mu.Lock()
	text, font, end, call := ind.text, ind.font, ind.end, ind.note.call
	ind.mu.Unlock()
	scale := dpiScale()
	screenW, _, _ := procGetSystemMetrics.Call(smCxScreen)
	sw, h, button := int(screenW), scale(34), 0
	if call {
		button = scale(84)
	}
	var rc rect
	hdc, _, _ := procGetDC.Call(hwnd)
	old, _, _ := procSelectObject.Call(hdc, font)
	t, _ := windows.UTF16FromString(text)
	procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&t[0])), uintptr(len(t)-1), uintptr(unsafe.Pointer(&rc)), dtSingleLine|dtCalcRect)
	procSelectObject.Call(hdc, old)
	procReleaseDC.Call(hwnd, hdc)
	w := min(max(int(rc.right)+scale(32), scale(460)), sw-button)
	x := (sw - w - button) / 2
	procSetWindowPos.Call(hwnd, hwndTopmost, uintptr(x), 0, uintptr(w), uintptr(h), swpNoActivate)
	procInvalidateRect.Call(hwnd, 0, 1)
	switch {
	case !call && end != 0:
		procDestroyWindow.Call(end)
	case call && end == 0:
		title, _ := windows.UTF16PtrFromString(lang.T("Görüşmeyi bitir", "End call"))
		end, _, _ = procCreateWindowExW.Call(wsExTopmost|wsExToolWindow|wsExNoActivate|wsExLayered,
			uintptr(unsafe.Pointer(indClass)), uintptr(unsafe.Pointer(title)), wsPopup,
			uintptr(x+w), 0, uintptr(button), uintptr(h), 0, 0, 0, 0)
		if end == 0 {
			return // callShown bunu hata sayar
		}
		ind.mu.Lock()
		ind.end = end
		ind.mu.Unlock()
		procSetLayeredWindowAttributes.Call(end, 0, 245, lwaAlpha)
		procShowWindow.Call(end, swShowNoActivate)
	case call:
		procSetWindowPos.Call(end, hwndTopmost, uintptr(x+w), 0, uintptr(button), uintptr(h), swpNoActivate)
		procInvalidateRect.Call(end, 0, 1)
	}
}

// runIndicator pencereyi kendi kilitli iş parçacığında oluşturur ve mesaj döngüsünü işletir.
func runIndicator(ready chan<- error) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	scale := dpiScale()
	sw, _, _ := procGetSystemMetrics.Call(smCxScreen)
	w, h := scale(460), scale(34)
	x := (int(sw) - w) / 2
	brush, _, _ := procCreateSolidBrush.Call(0x00201A16) // koyu (BGR)
	red, _, _ := procCreateSolidBrush.Call(0x002B2BC4)
	face, _ := windows.UTF16PtrFromString("Segoe UI")
	height := -scale(15)
	font, _, _ := procCreateFontW.Call(uintptr(height), 0, 0, 0, 600, 0, 0, 0, 1, 0, 0, 5, 0, uintptr(unsafe.Pointer(face)))
	title, _ := windows.UTF16PtrFromString(lang.T("Ekran paylaşımı", "Screen sharing"))
	hwnd, _, err := procCreateWindowExW.Call(
		wsExTopmost|wsExToolWindow|wsExNoActivate|wsExLayered|wsExTransparent,
		uintptr(unsafe.Pointer(indClass)), uintptr(unsafe.Pointer(title)), wsPopup,
		uintptr(x), 0, uintptr(w), uintptr(h), 0, 0, 0, 0)
	if hwnd == 0 {
		ready <- err
		return
	}
	ind.mu.Lock()
	ind.hwnd, ind.font, ind.brush, ind.red = hwnd, font, brush, red
	ind.mu.Unlock()
	procSetLayeredWindowAttributes.Call(hwnd, 0, 215, lwaAlpha)
	layoutIndicator(hwnd)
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
	for _, o := range []uintptr{font, brush, red} {
		procDeleteObject.Call(o)
	}
}

// Monitors, DXGI çıkış listesidir (yayın yokken screen.monitors).
func (o *WindowsOps) Monitors() (any, error) { return screenhelper.DXGIMonitors() }
