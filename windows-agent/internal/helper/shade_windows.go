//go:build windows

package helper

import (
	"context"
	"errors"
	"log/slog"
	"runtime"
	"slices"
	"strings"
	"sync"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/shellcom"
	"remotecontrol/windows-agent/internal/winlist"
)

var (
	procEnumDisplayMonitors  = modUser32.NewProc("EnumDisplayMonitors")
	procShowWindowAsync      = modUser32.NewProc("ShowWindowAsync")
	procGetAncestor          = modUser32.NewProc("GetAncestor")
	procSetForegroundWindow  = modUser32.NewProc("SetForegroundWindow")
	procSetThreadDesktop     = modUser32.NewProc("SetThreadDesktop")
	procRoundRect            = modGdi32.NewProc("RoundRect")
	procCreatePen            = modGdi32.NewProc("CreatePen")
	procGetDpiForMonitor     = windows.NewLazySystemDLL("shcore.dll").NewProc("GetDpiForMonitor")
	procSHQueryUserState     = windows.NewLazySystemDLL("shell32.dll").NewProc("SHQueryUserNotificationState")
	procGetKeyboardLayout    = modUser32.NewProc("GetKeyboardLayout")
	procActivateKeyboard     = modUser32.NewProc("ActivateKeyboardLayout")
	procGetKeyState          = modUser32.NewProc("GetKeyState")
	procIsIconic             = modUser32.NewProc("IsIconic")
	procIsWindowW            = modUser32.NewProc("IsWindow")
	procGetLocaleInfo        = windows.NewLazySystemDLL("kernel32.dll").NewProc("GetLocaleInfoW")
	procWTSDisconnectSession = modWtsapi32.NewProc("WTSDisconnectSession")
)

const (
	shadeTimer = 1
	// shadeEvery: pencerenin yeri, üstte oluşu ve öndeki uygulama bu aralıkla denetlenir.
	shadeEvery = 250 * time.Millisecond
	// shadeAskFor: "emin misiniz" sorusu bu kadar bekler.
	shadeAskFor = 8 * time.Second

	swHide        = 0
	swMinimize    = 6
	wmKeyDown     = 0x0100
	wmChar        = 0x0102
	wmEraseBkgnd  = 0x0014
	wmShade       = 0x8003 // WM_APP + 3: içerik değişti
	gaRoot        = 2
	fullScreenD3D = 3 // QUNS_RUNNING_D3D_FULL_SCREEN

	shadeBack   = 0x001A1512 // BGR
	shadeText   = 0x00F5F1EE
	shadeMuted  = 0x00B8AEA6
	shadeButton = 0x003A302A
	shadeFocus  = 0x00FFB27A
	shadeWarn   = 0x007AB4FF
)

// Karartma düğmeleri.
const (
	shadeMinimize = iota
	shadeAsk
	shadeSwitch
	shadeShutdown
	// Parola ve seçim (ADR-0070).
	shadeField
	shadeOpen
	shadeHalfHour
	shadeHour
	shadeFree
	shadeParent
	shadeBackOut
)

// shadeChoices düğmelerin seçimi; boş: vazgeç.
var shadeChoices = map[int]string{shadeHalfHour: "30", shadeHour: "60", shadeFree: "free", shadeParent: "parent", shadeBackOut: ""}

type monitorArea struct {
	rect
	dpi int
}

type shadeHit struct {
	rect
	button int
}

// WindowsShade, bütün monitörleri kaplayan penceredir. Bilgisayarı kapatma düğmesi hep vardır;
// Başlat menüsü ve Ctrl+Alt+Del de çalışır.
type WindowsShade struct {
	Log *slog.Logger
	// desktop yalnız testlerdedir: pencere görünmeyen bir masaüstünde açılır.
	desktop windows.Handle

	info func(string) winlist.FileInfo
	pad  *shadePad

	mu   sync.Mutex
	hwnd uintptr
	view ShadeView

	// yalnız pencerenin iş parçacığı
	area   rect
	hits   []shadeHit
	focus  int
	asked  time.Time
	want   bool          // ek süre istendi, henüz iletilmedi (mu altında)
	target winlist.Front // uygulama kuralında karartılan uygulama
	seen   uintptr       // son bakılan öndeki pencere
	inside bool          // seen karartılan uygulamanın
	appWnd uintptr       // karartılan uygulamanın penceresi; parola yazılırken odak bizdedir
	drawn  padView       // son çizilen kutu
	eat    bool          // düğmeye basan boşluk kutuya yazılmasın
	shown  bool
}

var (
	shadeOnce  sync.Once
	shadeClass *uint16
	shadeErr   error
	shadeOwner *WindowsShade
)

// NewWindowsShade karartma işlemlerini kurar.
func NewWindowsShade(log *slog.Logger) *WindowsShade {
	return &WindowsShade{Log: log, pad: newShadePad(), info: (&WindowsApps{files: map[string]winlist.FileInfo{}}).fileInfo}
}

// Front öndeki uygulamadır. Ağ yolundaki dosya okunmaz: süreç SYSTEM yetkilidir.
func (s *WindowsShade) Front() (FrontApp, bool) {
	if shadeInFront() {
		return FrontApp{Shade: true}, true
	}
	f, ok := winlist.Foreground()
	if !ok {
		return FrontApp{}, false
	}
	a, ok := frontApp(f, func(string, string) ([]string, string) { return nil, "" }, func(exe string) winlist.FileInfo {
		if len(exe) < 2 || exe[1] != ':' {
			return winlist.FileInfo{}
		}
		return s.info(exe)
	})
	a.System = ownFile(f.Exe)
	return a, ok
}

const shadeClassName = "RemoteControlShade"

// shadeInFront: öndeki pencere karartmanın kendisi.
func shadeInFront() bool { return className(foreground()) == shadeClassName }

func className(h uintptr) string {
	class := make([]uint16, 256)
	n, _ := windows.GetClassName(windows.HWND(h), &class[0], int32(len(class)))
	return windows.UTF16ToString(class[:max(n, 0)])
}

// Wait yanıtı kutuya verir ve yazılanı bekler.
func (s *WindowsShade) Wait(ctx context.Context, r ShadeReply) ShadeInput {
	return s.pad.wait(ctx, r, shadeWaitFor)
}

// Show pencereyi açar ya da yazısını değiştirir.
func (s *WindowsShade) Show(v ShadeView) (asked bool, err error) {
	shadeOnce.Do(func() {
		shadeClass, _ = windows.UTF16PtrFromString(shadeClassName)
		wc := wndClassEx{wndProc: windows.NewCallback(shadeWndProc), className: shadeClass}
		wc.size = uint32(unsafe.Sizeof(wc))
		cur, _, _ := procLoadCursorW.Call(0, 32512) // IDC_ARROW
		wc.cursor = windows.Handle(cur)
		if r, _, err := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc))); r == 0 {
			shadeErr = err
		}
		shadeOwner = s
	})
	if shadeErr != nil {
		return false, shadeErr
	}
	s.mu.Lock()
	hwnd, same := s.hwnd, s.view.App == v.App
	asked, s.want = s.want, false
	if asked && same { // başka uygulamaya geçildiyse istek oradan yeniden yapılır
		v.Ask = "pending" // istek bu yanıtla gidiyor
	}
	changed := s.view != v
	s.view = v
	s.mu.Unlock()
	if hwnd != 0 {
		if same {
			if !sendIndicator(hwnd, wmShade) {
				return false, errors.New("karartma penceresi yanıt vermiyor")
			}
			if changed {
				procInvalidateRect.Call(hwnd, 0, 1)
			}
			return asked, nil
		}
		s.Hide() // hedef uygulama değişti: pencere yeniden kurulur
	}
	ready := make(chan error, 1)
	go s.window(ready)
	return false, <-ready
}

// Hide pencereyi kapatır.
func (s *WindowsShade) Hide() {
	s.mu.Lock()
	hwnd := s.hwnd
	s.hwnd = 0
	s.mu.Unlock()
	if hwnd != 0 {
		// WM_CLOSE'u pencere kendi kabul etmez; kapatma özel iletiyledir.
		var res uintptr
		procSendMessageTimeoutW.Call(hwnd, wmShade, 1, 0, smtoAbortIfHung, 2000, uintptr(unsafe.Pointer(&res)))
	}
}

func (s *WindowsShade) window(ready chan<- error) {
	runtime.LockOSThread() // bırakılmaz: iş parçacığı pencereyle birlikte biter
	if s.desktop != 0 {
		if r, _, err := procSetThreadDesktop.Call(uintptr(s.desktop)); r == 0 {
			ready <- err
			return
		}
	}
	s.mu.Lock()
	v := s.view
	s.mu.Unlock()
	s.hits, s.focus, s.asked, s.target, s.seen, s.inside, s.shown, s.area = nil, -1, time.Time{}, winlist.Front{}, 0, false, false, rect{}
	s.appWnd, s.drawn, s.eat = 0, padView{}, false
	s.pad.reset()
	if v.Password != "" {
		s.focus = 0 // parola kutusu
	}
	style := uintptr(wsExTopmost | wsExToolWindow)
	if v.App != "" {
		style |= wsExNoActivate // odak uygulamada kalır: Alt+Tab ve Alt+F4 işler
		s.target, _ = winlist.Foreground()
	}
	// Kutu, öndeki uygulamanın klavye düzeniyle yazar; sürecin kendi düzeni başka olabilir.
	if tid, _ := windows.GetWindowThreadProcessId(windows.HWND(foreground()), nil); tid != 0 {
		if hkl, _, _ := procGetKeyboardLayout.Call(uintptr(tid)); hkl != 0 {
			procActivateKeyboard.Call(hkl, 0)
		}
	}
	title, _ := windows.UTF16PtrFromString(v.title() + ". " + v.body())
	hwnd, _, err := procCreateWindowExW.Call(style, uintptr(unsafe.Pointer(shadeClass)), uintptr(unsafe.Pointer(title)), wsPopup, 0, 0, 0, 0, 0, 0, 0, 0)
	if hwnd == 0 {
		ready <- errors.Join(errors.New("karartma penceresi açılamadı"), err)
		return
	}
	s.mu.Lock()
	s.hwnd = hwnd
	s.mu.Unlock()
	s.check(hwnd)
	procSetTimer.Call(hwnd, shadeTimer, uintptr(shadeEvery.Milliseconds()), 0)
	ready <- nil
	var m msg
	for {
		r, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(r) <= 0 {
			return
		}
		procTranslateMessage.Call(uintptr(unsafe.Pointer(&m))) // WM_CHAR için
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
}

// foreground öndeki penceredir (kökü).
func foreground() uintptr {
	h, _, _ := procGetForegroundWindow.Call()
	if r, _, _ := procGetAncestor.Call(h, gaRoot); r != 0 {
		return r
	}
	return h
}

// check pencereyi bütün monitörlerin üstünde tutar; uygulama kuralında yalnız o uygulama
// öndeyken gösterir.
func (s *WindowsShade) check(hwnd uintptr) {
	s.mu.Lock()
	v := s.view
	s.mu.Unlock()
	fg := foreground()
	want := true
	if v.App != "" {
		if fg != s.seen && fg != hwnd {
			s.seen = fg
			f, ok := winlist.Foreground()
			if s.inside = ok && sameFront(f, s.target); s.inside {
				s.appWnd = fg
			}
		}
		want = s.inside
		if fg == hwnd { // parola yazılıyor: uygulama kapanınca ya da küçülünce karartma da kalkar
			alive, _, _ := procIsWindowW.Call(s.appWnd)
			small, _, _ := procIsIconic.Call(s.appWnd)
			want = alive != 0 && small == 0
		}
	}
	if !want {
		if s.shown {
			s.shown = false
			procShowWindow.Call(hwnd, swHide)
		}
		return
	}
	// Tam ekran (exclusive) oyun üstteki pencereyi göstermez: önce küçültülür.
	var state uint32
	if r, _, _ := procSHQueryUserState.Call(uintptr(unsafe.Pointer(&state))); r == 0 && state == fullScreenD3D && fg != 0 && fg != hwnd {
		procShowWindowAsync.Call(fg, swMinimize)
	}
	area := virtualArea(monitors())
	flags := uintptr(swpNoActivate)
	procSetWindowPos.Call(hwnd, hwndTopmost, uintptr(area.left), uintptr(area.top), uintptr(area.right-area.left), uintptr(area.bottom-area.top), flags)
	if area != s.area {
		s.area = area
		procInvalidateRect.Call(hwnd, 0, 1)
	}
	first := !s.shown
	if first {
		s.shown = true
		procShowWindow.Call(hwnd, swShowNoActivate)
	}
	if v.App == "" && fg != hwnd && (first || fg != s.seen) && !shellInFront(fg) {
		shellcom.AllowForeground()
		procSetForegroundWindow.Call(hwnd)
	}
	if v.App == "" {
		s.seen = fg
	}
	if !s.asked.IsZero() && time.Since(s.asked) > shadeAskFor {
		s.asked = time.Time{}
		procInvalidateRect.Call(hwnd, 0, 1)
	}
}

func sameFront(a, b winlist.Front) bool {
	return a.Exe == b.Exe && a.Package == b.Package && (a.Exe != "" || a.Package != "" || a.AUMID == b.AUMID)
}

// shellInFront: Başlat menüsü ya da görev çubuğu açık; odak geri alınmaz ki bilgisayar oradan da
// kapatılabilsin.
func shellInFront(h uintptr) bool {
	return slices.Contains([]string{"Windows.UI.Core.CoreWindow", "Shell_TrayWnd", "Shell_SecondaryTrayWnd", "XamlExplorerHostIslandWindow"}, className(h))
}

var (
	monitorList []monitorArea // yalnız enumMonitors çağrısı sürerken
	monitorMu   sync.Mutex
	monitorProc = syscall.NewCallback(func(h, _, r, _ uintptr) uintptr {
		m := monitorArea{rect: **(**rect)(unsafe.Pointer(&r)), dpi: 96}
		var x, y uint32
		if e, _, _ := procGetDpiForMonitor.Call(h, 0, uintptr(unsafe.Pointer(&x)), uintptr(unsafe.Pointer(&y))); e == 0 && x > 0 {
			m.dpi = int(x)
		}
		monitorList = append(monitorList, m)
		return 1
	})
)

func monitors() []monitorArea {
	monitorMu.Lock()
	defer monitorMu.Unlock()
	monitorList = nil
	procEnumDisplayMonitors.Call(0, 0, monitorProc, 0)
	return monitorList
}

func virtualArea(list []monitorArea) (a rect) {
	for i, m := range list {
		if i == 0 {
			a = m.rect
			continue
		}
		a = rect{min(a.left, m.left), min(a.top, m.top), max(a.right, m.right), max(a.bottom, m.bottom)}
	}
	return a
}

func (s *WindowsShade) buttons(v ShadeView, p padView) (b []int) {
	if p.choose {
		return []int{shadeHalfHour, shadeHour, shadeFree, shadeParent, shadeBackOut}
	}
	if v.Password != "" {
		b = append(b, shadeField, shadeOpen)
	}
	if v.Ask != "pending" && v.Ask != "closed" && !v.Paused {
		b = append(b, shadeAsk)
	}
	if v.App != "" {
		return append(b, shadeMinimize, shadeShutdown)
	}
	return append(b, shadeSwitch, shadeShutdown)
}

func (s *WindowsShade) label(b int, v ShadeView) string {
	switch b {
	case shadeMinimize:
		return lang.T("Uygulamayı küçült", "Minimize the app")
	case shadeAsk:
		if v.Blocked {
			return lang.T("İzin iste", "Ask for permission")
		}
		return lang.T("Ek süre iste", "Ask for more time")
	case shadeSwitch:
		return lang.T("Hesap değiştir", "Switch account")
	case shadeOpen:
		return lang.T("Aç", "Open")
	case shadeHalfHour:
		return lang.T("30 dakika", "30 minutes")
	case shadeHour:
		return lang.T("1 saat", "1 hour")
	case shadeFree:
		return lang.T("Bugün serbest", "Free today")
	case shadeParent:
		return lang.T("Ben kullanıyorum", "I'm using it")
	case shadeBackOut:
		return lang.T("Vazgeç", "Cancel")
	}
	if !s.asked.IsZero() {
		return lang.T("Kapatmak için yeniden tıklayın", "Click again to shut down")
	}
	return lang.T("Bilgisayarı kapat", "Shut down the computer")
}

// draw yazıyı ve düğmeleri her monitörün ortasına çizer; origin pencerenin sol üstüdür.
func (s *WindowsShade) draw(hdc uintptr, v ShadeView, list []monitorArea) (hits []shadeHit) {
	all := virtualArea(list)
	p := s.pad.view(time.Now())
	title, body := v.title(), v.body()
	if p.choose {
		title, body = lang.T("Ne kadar açılsın?", "How long should it stay open?"), lang.T("“Ben kullanıyorum” süreyi saymaz; ekran kilitlenince, bilgisayar uyuyunca ya da yarım saat dokunulmayınca biter.", "“I'm using it” doesn't count time; it ends when the screen locks, the computer sleeps or after half an hour without input.")
	}
	brush, _, _ := procCreateSolidBrush.Call(shadeBack)
	full := rect{0, 0, all.right - all.left, all.bottom - all.top}
	procFillRect.Call(hdc, uintptr(unsafe.Pointer(&full)), brush)
	procDeleteObject.Call(brush)
	procSetBkMode.Call(hdc, bkTransparent)
	for _, m := range list {
		scale := func(n int) int32 { return int32(n * m.dpi / 96) }
		left, top := m.left-all.left, m.top-all.top
		width, height := m.right-m.left, m.bottom-m.top
		w := min(scale(620), width-scale(32))
		x := left + (width-w)/2
		y := top + height/2 - scale(130)
		if v.Password != "" {
			y = max(top+height/2-scale(270), top+scale(16))
		}
		text := func(t string, size, weight int, color, flags uintptr, rc rect) rect {
			font := noticeFont(int(scale(size)), weight)
			old, _, _ := procSelectObject.Call(hdc, font)
			procSetTextColor.Call(hdc, color)
			u, _ := windows.UTF16FromString(t)
			p, r := uintptr(unsafe.Pointer(&u[0])), uintptr(unsafe.Pointer(&rc))
			procDrawTextW.Call(hdc, p, uintptr(len(u)-1), r, flags|dtCalcRect)
			rc.left, rc.right = x, x+w // ölçüm daraltır; ortalama bütün genişliğe göredir
			procDrawTextW.Call(hdc, p, uintptr(len(u)-1), r, flags)
			procSelectObject.Call(hdc, old)
			procDeleteObject.Call(font)
			return rc
		}
		rc := text(title, 30, 600, shadeText, dtCenter|dtWordBreak|dtNoPrefix, rect{x, y, x + w, y})
		rc = text(body, 18, 400, shadeMuted, dtCenter|dtWordBreak|dtNoPrefix, rect{x, rc.bottom + scale(14), x + w, 0})
		y = rc.bottom + scale(32)
		for i, b := range s.buttons(v, p) {
			bw := min(scale(300), w)
			if b == shadeField {
				rc = text(v.ask(), 15, 600, shadeText, dtCenter|dtWordBreak|dtNoPrefix, rect{x, y, x + w, y})
				y = rc.bottom + scale(8)
			}
			r := rect{left + (width-bw)/2, y, left + (width+bw)/2, y + scale(48)}
			color := uintptr(shadeButton)
			if i == s.focus {
				color = shadeFocus
			}
			if b == shadeField {
				drawField(hdc, r, p, i == s.focus, scale, color)
			} else {
				drawButton(hdc, r, s.label(b, v), int(scale(17)), int(scale(16)), int(scale(2)), color)
			}
			hits = append(hits, shadeHit{r, b})
			y = r.bottom + scale(12)
			if hint := p.hint; b == shadeField {
				if hint == "" && s.focus == i && capsLock() {
					hint = lang.T("Büyük harf kilidi (Caps Lock) açık.", "Caps Lock is on.")
				}
				if hint != "" {
					rc = text(hint, 15, 400, shadeWarn, dtCenter|dtWordBreak|dtNoPrefix, rect{x, r.bottom + scale(6), x + w, 0})
					y = rc.bottom + scale(10)
				}
			}
			if b == shadeOpen {
				y += scale(16)
			}
		}
	}
	return hits
}

func capsLock() bool {
	r, _, _ := procGetKeyState.Call(0x14) // VK_CAPITAL
	return r&1 != 0
}

// layoutName, etkin klavye düzeninin iki harfli dilidir ("TR").
func layoutName() string {
	hkl, _, _ := procGetKeyboardLayout.Call(0)
	buf := make([]uint16, 9)
	n, _, _ := procGetLocaleInfo.Call(hkl&0xFFFF, 0x59, uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf))) // LOCALE_SISO639LANGNAME
	if n < 2 {
		return ""
	}
	return strings.ToUpper(windows.UTF16ToString(buf))
}

// drawField parola kutusudur: yazılan yalnız noktalarla, sağda klavye dili.
func drawField(hdc uintptr, r rect, p padView, focused bool, scale func(int) int32, edge uintptr) {
	t := strings.Repeat("●", min(p.typed, 18))
	color := uintptr(shadeText)
	switch {
	case p.busy:
		t, color = lang.T("Denetleniyor…", "Checking…"), shadeMuted
	case t == "" && !p.locked:
		t, color = lang.T("Şifreyi yazın", "Enter the password"), shadeMuted
		if focused {
			t = "│ " + t
		}
	}
	drawBox(hdc, r, t, int(scale(17)), int(scale(16)), int(scale(2)), edge, shadeBack, color)
	if l := layoutName(); l != "" && !p.busy {
		font := noticeFont(int(scale(12)), 600)
		old, _, _ := procSelectObject.Call(hdc, font)
		procSetTextColor.Call(hdc, shadeMuted)
		u, _ := windows.UTF16FromString(l)
		in := rect{r.right - scale(40), r.top, r.right - scale(8), r.bottom}
		procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&u[0])), uintptr(len(u)-1), uintptr(unsafe.Pointer(&in)), dtCenter|dtVCenter|dtSingleLine|dtNoPrefix)
		procSelectObject.Call(hdc, old)
		procDeleteObject.Call(font)
	}
}

// drawButton yuvarlak köşeli düğmeyi ve yazısını çizer.
func drawButton(hdc uintptr, r rect, label string, size, corner, line int, edge uintptr) {
	drawBox(hdc, r, label, size, corner, line, edge, shadeButton, shadeText)
}

func drawBox(hdc uintptr, r rect, label string, size, corner, line int, edge, back, color uintptr) {
	brush, _, _ := procCreateSolidBrush.Call(back)
	pen, _, _ := procCreatePen.Call(0, uintptr(line), edge)
	oldPen, _, _ := procSelectObject.Call(hdc, pen)
	oldBrush, _, _ := procSelectObject.Call(hdc, brush)
	procRoundRect.Call(hdc, uintptr(r.left), uintptr(r.top), uintptr(r.right), uintptr(r.bottom), uintptr(corner), uintptr(corner))
	font := noticeFont(size, 600)
	oldFont, _, _ := procSelectObject.Call(hdc, font)
	procSetTextColor.Call(hdc, color)
	procSetBkMode.Call(hdc, bkTransparent)
	t, _ := windows.UTF16FromString(label)
	procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(&t[0])), uintptr(len(t)-1), uintptr(unsafe.Pointer(&r)), dtCenter|dtVCenter|dtSingleLine|dtNoPrefix)
	procSelectObject.Call(hdc, oldFont)
	procSelectObject.Call(hdc, oldBrush)
	procSelectObject.Call(hdc, oldPen)
	for _, o := range []uintptr{font, brush, pen} {
		procDeleteObject.Call(o)
	}
}

func (s *WindowsShade) press(hwnd uintptr, b int) {
	switch b {
	case shadeMinimize:
		fg := foreground()
		if fg == hwnd {
			fg = s.appWnd
		}
		if fg != 0 {
			procShowWindowAsync.Call(fg, swMinimize)
		}
	case shadeAsk:
		s.mu.Lock()
		s.want, s.view.Ask = true, "pending"
		s.mu.Unlock()
		if s.focus >= 0 { // düğme kalkınca sıra kaymasın
			s.focus = -1
		}
	case shadeField:
		s.focus = 0
		if foreground() != hwnd { // uygulama karartmasında odak uygulamadadır
			shellcom.AllowForeground()
			procSetForegroundWindow.Call(hwnd)
		}
	case shadeOpen:
		s.pad.submit()
		s.focus = 0
	case shadeHalfHour, shadeHour, shadeFree, shadeParent, shadeBackOut:
		s.pad.choose(shadeChoices[b])
	case shadeSwitch:
		// Oturum açma ekranı gelir; programlar açık kalır.
		if r, _, err := procWTSDisconnectSession.Call(0, uintptr(0xFFFFFFFF), 0); r == 0 {
			s.Log.Warn("oturum ayrılamadı", "err", err)
			procLockWorkStation.Call()
		}
	case shadeShutdown:
		if s.asked.IsZero() {
			s.asked = time.Now()
			break
		}
		s.asked = time.Time{}
		// Zorlanmaz: kaydedilmemiş iş varsa Windows sorar.
		if err := (power.WindowsOS{}).Shutdown(false, 0, false, "Süre sınırı ekranından kapatıldı"); err != nil {
			s.Log.Warn("bilgisayar kapatılamadı", "err", err)
		}
	}
	procInvalidateRect.Call(hwnd, 0, 1)
}

func shadeWndProc(hwnd, m, wp, lp uintptr) uintptr {
	s := shadeOwner
	s.mu.Lock()
	v := s.view
	s.mu.Unlock()
	pad := s.pad.view(time.Now())
	if pad.choose != s.drawn.choose { // parola doğru ya da seçim bitti: sıra baştan
		s.focus = -1
		if !pad.choose {
			s.focus = 0
		}
	}
	if pad != s.drawn {
		s.drawn = pad
		procInvalidateRect.Call(hwnd, 0, 1)
	}
	switch uint32(m) {
	case wmPaint:
		var ps paintStruct
		hdc, _, _ := procBeginPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		s.hits = s.draw(hdc, v, monitors())
		procEndPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		return 0
	case wmEraseBkgnd:
		return 1
	case wmShade:
		if wp == 1 {
			procDestroyWindow.Call(hwnd)
			return 0
		}
		s.check(hwnd)
		return 0
	case wmTimer, wmDisplayChange:
		s.check(hwnd)
		return 0
	case wmMouseActivate:
		if v.App != "" {
			return maNoActivate
		}
	case wmLButtonUp:
		x, y := int32(int16(lp)), int32(int16(lp>>16))
		for _, h := range s.hits {
			if x >= h.left && x < h.right && y >= h.top && y < h.bottom {
				s.press(hwnd, h.button)
				break
			}
		}
		return 0
	case wmKeyDown:
		b := s.buttons(v, pad)
		s.focus = min(s.focus, len(b)-1)
		field := s.focus >= 0 && b[s.focus] == shadeField
		switch wp {
		case 0x09, 0x27, 0x28: // Tab, sağ, aşağı
			s.focus = (s.focus + 1) % len(b)
		case 0x25, 0x26: // sol, yukarı
			s.focus = (max(s.focus, 0) + len(b) - 1) % len(b)
		case 0x0D, 0x20: // Enter, boşluk
			switch {
			case field && wp == 0x0D:
				s.press(hwnd, shadeOpen)
			case field:
			case s.focus >= 0:
				s.eat = wp == 0x20
				s.press(hwnd, b[s.focus])
			}
		}
		procInvalidateRect.Call(hwnd, 0, 1)
		return 0
	case wmChar:
		b := s.buttons(v, pad)
		if s.eat {
			s.eat = false
		} else if s.focus >= 0 && s.focus < len(b) && b[s.focus] == shadeField {
			s.pad.key(uint16(wp))
			procInvalidateRect.Call(hwnd, 0, 1)
		}
		return 0
	case wmClose:
		return 0 // Alt+F4 karartmayı kapatmaz
	case wmDestroy:
		procPostQuitMessage.Call(0)
		return 0
	}
	r, _, _ := procDefWindowProcW.Call(hwnd, m, wp, lp)
	return r
}
