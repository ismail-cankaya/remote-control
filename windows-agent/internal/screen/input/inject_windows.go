//go:build windows

package input

import (
	"fmt"
	"unicode/utf16"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	user32                            = windows.NewLazySystemDLL("user32.dll")
	procSendInput                     = user32.NewProc("SendInput")
	procGetSystemMetrics              = user32.NewProc("GetSystemMetrics")
	procSetProcessDpiAwarenessContext = user32.NewProc("SetProcessDpiAwarenessContext")
)

const (
	inputMouse    = 0
	inputKeyboard = 1

	mouseeventfMove        = 0x0001
	mouseeventfLeftDown    = 0x0002
	mouseeventfLeftUp      = 0x0004
	mouseeventfRightDown   = 0x0008
	mouseeventfRightUp     = 0x0010
	mouseeventfMiddleDown  = 0x0020
	mouseeventfMiddleUp    = 0x0040
	mouseeventfXDown       = 0x0080
	mouseeventfXUp         = 0x0100
	mouseeventfWheel       = 0x0800
	mouseeventfHWheel      = 0x1000
	mouseeventfVirtualDesk = 0x4000
	mouseeventfAbsolute    = 0x8000

	keyeventfExtendedKey = 0x0001
	keyeventfKeyUp       = 0x0002
	keyeventfUnicode     = 0x0004
	keyeventfScanCode    = 0x0008

	smXVirtualScreen  = 76
	smYVirtualScreen  = 77
	smCXVirtualScreen = 78
	smCYVirtualScreen = 79

	// InputMark, uyguladığımız girişin dwExtraInfo işaretidir. Kumandanın klavye kancası
	// (desktop-app/windows/runner/key_capture_logic) işaretli tuşu yakalamaz: iki PC birbirini
	// izlerken tuş döngüsü olmaz (ADR-0035 §4). İki tarafta aynı kalmalıdır.
	InputMark uintptr = 0x52434931

	dpiAwarenessPerMonitorV2 = ^uintptr(3) // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4
)

// winInput, amd64'te INPUT yapısıdır (40 bayt); birleşim alanı fare ya da klavye olarak
// doldurulur.
type winInput struct {
	typ uint32
	_   uint32
	u   [32]byte
}

type mouseInput struct {
	dx, dy    int32
	mouseData uint32
	flags     uint32
	time      uint32
	_         uint32
	extra     uintptr
}

type keybdInput struct {
	vk, scan uint16
	flags    uint32
	time     uint32
	_        uint32
	extra    uintptr
}

func mouse(m mouseInput) winInput {
	in := winInput{typ: inputMouse}
	m.extra = InputMark
	*(*mouseInput)(unsafe.Pointer(&in.u[0])) = m
	return in
}

func keybd(k keybdInput) winInput {
	in := winInput{typ: inputKeyboard}
	k.extra = InputMark
	*(*keybdInput)(unsafe.Pointer(&in.u[0])) = k
	return in
}

func send(in ...winInput) error {
	if len(in) == 0 {
		return nil
	}
	r, _, e := procSendInput.Call(uintptr(len(in)), uintptr(unsafe.Pointer(&in[0])), unsafe.Sizeof(in[0]))
	if int(r) != len(in) {
		return fmt.Errorf("SendInput: %w", e)
	}
	return nil
}

func metric(i uintptr) int32 {
	r, _, _ := procGetSystemMetrics.Call(i)
	return int32(r)
}

// SetDPIAware süreci monitör başına DPI farkında yapar (koordinatlar fiziksel piksel olur).
func SetDPIAware() error {
	if r, _, e := procSetProcessDpiAwarenessContext.Call(dpiAwarenessPerMonitorV2); r == 0 {
		return fmt.Errorf("SetProcessDpiAwarenessContext: %w", e)
	}
	return nil
}

// SendInputInjector, girişi SendInput ile uygular (çağıran iş parçacığının masaüstüne).
type SendInputInjector struct{}

// Move imleci sanal masaüstündeki (x, y) pikseline taşır.
func (SendInputInjector) Move(x, y int) error {
	vx, vy := metric(smXVirtualScreen), metric(smYVirtualScreen)
	vw, vh := metric(smCXVirtualScreen), metric(smCYVirtualScreen)
	if vw <= 1 || vh <= 1 {
		return fmt.Errorf("sanal ekran boyutu okunamadı")
	}
	nx := (int64(x) - int64(vx)) * 65535 / int64(vw-1)
	ny := (int64(y) - int64(vy)) * 65535 / int64(vh-1)
	return send(mouse(mouseInput{dx: int32(nx), dy: int32(ny),
		flags: mouseeventfMove | mouseeventfAbsolute | mouseeventfVirtualDesk}))
}

// MoveBy imleci bulunduğu yerden kaydırır; Windows fare hızı ayarı gerçek faredeki gibi uygulanır.
func (SendInputInjector) MoveBy(dx, dy int) error {
	return send(mouse(mouseInput{dx: int32(dx), dy: int32(dy), flags: mouseeventfMove}))
}

func (SendInputInjector) Button(b string, down bool) error {
	m, ok := buttonInput(b, down)
	if !ok {
		return nil
	}
	return send(mouse(m))
}

// buttonInput düğmenin SendInput bayraklarıdır; yan düğmeler (geri, ileri) XBUTTON1/2'dir.
func buttonInput(b string, down bool) (mouseInput, bool) {
	var downFlag, upFlag, data uint32
	switch b {
	case "left":
		downFlag, upFlag = mouseeventfLeftDown, mouseeventfLeftUp
	case "right":
		downFlag, upFlag = mouseeventfRightDown, mouseeventfRightUp
	case "middle":
		downFlag, upFlag = mouseeventfMiddleDown, mouseeventfMiddleUp
	case "back":
		downFlag, upFlag, data = mouseeventfXDown, mouseeventfXUp, 1
	case "forward":
		downFlag, upFlag, data = mouseeventfXDown, mouseeventfXUp, 2
	default:
		return mouseInput{}, false
	}
	if down {
		return mouseInput{flags: downFlag, mouseData: data}, true
	}
	return mouseInput{flags: upFlag, mouseData: data}, true
}

func (SendInputInjector) Wheel(dx, dy int) error {
	var in []winInput
	if dy != 0 {
		in = append(in, mouse(mouseInput{mouseData: uint32(int32(dy)), flags: mouseeventfWheel}))
	}
	if dx != 0 {
		in = append(in, mouse(mouseInput{mouseData: uint32(int32(dx)), flags: mouseeventfHWheel}))
	}
	return send(in...)
}

func (SendInputInjector) Key(vk, scan uint16, extended, down bool) error {
	f := uint32(keyeventfScanCode)
	if extended {
		f |= keyeventfExtendedKey
	}
	if !down {
		f |= keyeventfKeyUp
	}
	return send(keybd(keybdInput{vk: vk, scan: scan, flags: f}))
}

// Text her UTF-16 birimini KEYEVENTF_UNICODE ile basıp bırakır (klavye düzeninden bağımsız).
func (SendInputInjector) Text(s string) error {
	var in []winInput
	for _, u := range utf16.Encode([]rune(s)) {
		in = append(in,
			keybd(keybdInput{scan: u, flags: keyeventfUnicode}),
			keybd(keybdInput{scan: u, flags: keyeventfUnicode | keyeventfKeyUp}))
	}
	return send(in...)
}
