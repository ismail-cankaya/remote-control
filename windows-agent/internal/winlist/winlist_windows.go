//go:build windows

package winlist

import (
	"errors"
	"fmt"
	"sync"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/shellcom"
)

var (
	user32                      = windows.NewLazySystemDLL("user32.dll")
	procGetWindowTextW          = user32.NewProc("GetWindowTextW")
	procGetWindowLongPtrW       = user32.NewProc("GetWindowLongPtrW")
	procGetWindow               = user32.NewProc("GetWindow")
	procGetAncestor             = user32.NewProc("GetAncestor")
	procIsIconic                = user32.NewProc("IsIconic")
	procShowWindowAsync         = user32.NewProc("ShowWindowAsync")
	procSetForegroundWindow     = user32.NewProc("SetForegroundWindow")
	procPostMessageW            = user32.NewProc("PostMessageW")
	procIsWindowEnabled         = user32.NewProc("IsWindowEnabled")
	procGetLastActivePopup      = user32.NewProc("GetLastActivePopup")
	procDwmGetWindowAttribute   = windows.NewLazySystemDLL("dwmapi.dll").NewProc("DwmGetWindowAttribute")
	procSHGetPropStoreForWindow = windows.NewLazySystemDLL("shell32.dll").NewProc("SHGetPropertyStoreForWindow")
	iidPropertyStore            = shellcom.GUID("{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}")
	gwlExStyle                  = ^uintptr(19) // -20
	enumMu                      sync.Mutex
	enumOut                     []uintptr
	enumCallback                = windows.NewCallback(func(h, _ uintptr) uintptr { enumOut = append(enumOut, h); return 1 })
)

const (
	wsExToolWindow = 0x00000080
	wsExAppWindow  = 0x00040000
	wsExNoActivate = 0x08000000
	gwOwner        = 4
	gaRootOwner    = 3
	dwmwaCloaked   = 14
	swRestore      = 9
	wmClose        = 0x0010

	// activateWait, pencerenin öne gelmesinin beklendiği süredir.
	activateWait = 600 * time.Millisecond
)

type winSystem struct {
	mu    sync.Mutex
	descs map[string]string // .exe → program adı
}

// NewManager bu oturumun pencerelerini yönetir.
func NewManager(lookup AppLookup) *Manager {
	return &Manager{sys: &winSystem{descs: map[string]string{}}, lookup: lookup}
}

func topWindows() ([]uintptr, error) {
	enumMu.Lock()
	defer enumMu.Unlock()
	enumOut = nil
	if err := windows.EnumWindows(enumCallback, nil); err != nil {
		return nil, fmt.Errorf("EnumWindows: %w", err)
	}
	return enumOut, nil
}

func (s *winSystem) Windows() (out []Raw, err error) {
	shellcom.RunSTA(func() {
		var hs []uintptr
		if hs, err = topWindows(); err != nil {
			return
		}
		fg := rootOwner(uintptr(windows.GetForegroundWindow()))
		for _, h := range hs {
			// Kendi penceremizin başlığını okumak onun iş parçacığını bekletir; önce elenir.
			var pid uint32
			if windows.GetWindowThreadProcessId(windows.HWND(h), &pid); pid == windows.GetCurrentProcessId() {
				continue
			}
			w := readStyle(h)
			// Ayrıntılar yalnız listelenecek pencereler için okunur.
			if !OnTaskbar(w) {
				continue
			}
			var ok bool
			if w.PID, w.Start, ok = s.Owner(h); !ok {
				continue
			}
			w.Active = h == fg
			w.Exe = exePath(w.PID)
			w.AUMID = windowAUMID(h)
			out = append(out, w)
		}
	})
	return out, err
}

func readStyle(h uintptr) Raw {
	ex, _, _ := procGetWindowLongPtrW.Call(h, gwlExStyle)
	owner, _, _ := procGetWindow.Call(h, gwOwner)
	iconic, _, _ := procIsIconic.Call(h)
	var cloaked uint32
	procDwmGetWindowAttribute.Call(h, dwmwaCloaked, uintptr(unsafe.Pointer(&cloaked)), unsafe.Sizeof(cloaked))
	// Başka işlemin penceresinde başlık bellekten okunur; yanıt vermeyen pencere bekletmez.
	title := make([]uint16, 512)
	n, _, _ := procGetWindowTextW.Call(h, uintptr(unsafe.Pointer(&title[0])), uintptr(len(title)))
	class := make([]uint16, 256)
	cn, _ := windows.GetClassName(windows.HWND(h), &class[0], int32(len(class)))
	return Raw{
		HWND: h, Title: windows.UTF16ToString(title[:n]), Class: windows.UTF16ToString(class[:max(cn, 0)]),
		Visible: windows.IsWindowVisible(windows.HWND(h)), Cloaked: cloaked != 0,
		Tool: ex&wsExToolWindow != 0, AppWindow: ex&wsExAppWindow != 0, NoActivate: ex&wsExNoActivate != 0,
		Owned: owner != 0, Minimized: iconic != 0,
	}
}

func rootOwner(h uintptr) uintptr {
	if h == 0 {
		return 0
	}
	r, _, _ := procGetAncestor.Call(h, gaRootOwner)
	if r == 0 {
		return h
	}
	return r
}

func (s *winSystem) Owner(h uintptr) (uint32, uint64, bool) {
	var pid uint32
	if _, err := windows.GetWindowThreadProcessId(windows.HWND(h), &pid); err != nil || pid == 0 {
		return 0, 0, false
	}
	p, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return pid, 0, true
	}
	defer windows.CloseHandle(p)
	var c, e, k, u windows.Filetime
	if windows.GetProcessTimes(p, &c, &e, &k, &u) != nil {
		return pid, 0, true
	}
	return pid, uint64(c.HighDateTime)<<32 | uint64(c.LowDateTime), true
}

func exePath(pid uint32) string {
	p, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return ""
	}
	defer windows.CloseHandle(p)
	buf := make([]uint16, 1024)
	n := uint32(len(buf))
	if windows.QueryFullProcessImageName(p, 0, &buf[0], &n) != nil {
		return ""
	}
	return windows.UTF16ToString(buf[:n])
}

func windowAUMID(h uintptr) string {
	var store *shellcom.Obj
	r, _, _ := procSHGetPropStoreForWindow.Call(h, uintptr(unsafe.Pointer(&iidPropertyStore)), uintptr(unsafe.Pointer(&store)))
	if shellcom.Check(r) != nil || store == nil {
		return ""
	}
	defer store.Release()
	return shellcom.StoreString(store, shellcom.KeyAppUserModelID)
}

func (s *winSystem) Description(exe string) string {
	s.mu.Lock()
	d, ok := s.descs[exe]
	s.mu.Unlock()
	if ok {
		return d
	}
	d = fileDescription(exe) // dosya okur; kilit tutulmaz
	s.mu.Lock()
	s.descs[exe] = d
	s.mu.Unlock()
	return d
}

func fileDescription(exe string) string {
	var zero windows.Handle
	n, err := windows.GetFileVersionInfoSize(exe, &zero)
	if err != nil || n == 0 || n > 1<<20 {
		return ""
	}
	buf := make([]byte, n)
	if windows.GetFileVersionInfo(exe, 0, n, unsafe.Pointer(&buf[0])) != nil {
		return ""
	}
	var tr *[2]uint16
	var l uint32
	if windows.VerQueryValue(unsafe.Pointer(&buf[0]), `\VarFileInfo\Translation`, unsafe.Pointer(&tr), &l) != nil || l < 4 {
		return ""
	}
	var p *uint16
	q := fmt.Sprintf(`\StringFileInfo\%04x%04x\FileDescription`, tr[0], tr[1])
	if windows.VerQueryValue(unsafe.Pointer(&buf[0]), q, unsafe.Pointer(&p), &l) != nil || l == 0 {
		return ""
	}
	return windows.UTF16ToString(unsafe.Slice(p, l))
}

func (s *winSystem) Close(h uintptr) error {
	// Pencere soru sorarken (ör. "kaydedilsin mi?") devre dışıdır ve çarpısına basılamaz;
	// ikinci WM_CLOSE sorunun altından kapatabilir. Onun yerine soru öne getirilir.
	if r, _, _ := procIsWindowEnabled.Call(h); r == 0 && windows.IsWindow(windows.HWND(h)) {
		_ = s.Activate(h)
		return nil
	}
	// Post: yanıt vermeyen pencere beklenmez.
	if r, _, err := procPostMessageW.Call(h, wmClose, 0, 0); r == 0 {
		if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
			return ErrElevated
		}
		return ErrNotFound
	}
	return nil
}

func (s *winSystem) Activate(h uintptr) error {
	if fg := uintptr(windows.GetForegroundWindow()); fg != 0 && fg == activePopup(h) {
		return nil
	}
	denied := false
	if r, _, _ := procIsIconic.Call(h); r != 0 {
		if r, _, err := procShowWindowAsync.Call(h, swRestore); r == 0 && errors.Is(err, windows.ERROR_ACCESS_DENIED) {
			denied = true
		}
	}
	target := activePopup(h)
	for _, try := range foregroundMethods {
		try(target)
		if waitForeground(h, activateWait/time.Duration(len(foregroundMethods))) {
			return nil
		}
	}
	if denied || elevated(h) {
		return ErrElevated
	}
	return ErrNotForeground
}

// activePopup, pencerenin açık iletişim kutusudur; yoksa kendisi (görev çubuğu gibi).
func activePopup(h uintptr) uintptr {
	if p, _, _ := procGetLastActivePopup.Call(h); p != 0 && windows.IsWindowVisible(windows.HWND(p)) {
		return p
	}
	return h
}

// foregroundMethods, pencereyi öne getirme yolları; sırayla denenir. Windows, arka plandaki
// işlemin odağı almasını engeller. GERÇEK WINDOWS'TA DENENMEDİ (Faz 10, Task 1): sonuca göre
// yalnız bu liste değişir.
var foregroundMethods = []func(h uintptr){
	func(h uintptr) { procSetForegroundWindow.Call(h) },
	func(h uintptr) {
		shellcom.AllowForeground()
		procSetForegroundWindow.Call(h)
	},
}

// isForeground: ön plandaki pencere h ya da onun açtığı bir iletişim kutusu mu?
func isForeground(h uintptr) bool {
	fg := uintptr(windows.GetForegroundWindow())
	return fg != 0 && (fg == h || rootOwner(fg) == rootOwner(h))
}

func waitForeground(h uintptr, d time.Duration) bool {
	for end := time.Now().Add(d); ; time.Sleep(20 * time.Millisecond) {
		if isForeground(h) {
			return true
		}
		if time.Now().After(end) {
			return false
		}
	}
}

// elevated: pencerenin işlemi bu işlemden yüksek yetkili mi? Okunamazsa evet sayılır.
func elevated(h uintptr) bool {
	var pid uint32
	if _, err := windows.GetWindowThreadProcessId(windows.HWND(h), &pid); err != nil {
		return false
	}
	p, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return true
	}
	defer windows.CloseHandle(p)
	var tok windows.Token
	if windows.OpenProcessToken(p, windows.TOKEN_QUERY, &tok) != nil {
		return true
	}
	defer tok.Close()
	return tok.IsElevated() && !windows.GetCurrentProcessToken().IsElevated()
}
