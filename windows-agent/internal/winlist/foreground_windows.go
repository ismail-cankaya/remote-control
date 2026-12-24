//go:build windows

package winlist

import (
	"fmt"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/shellcom"
)

var (
	procFindWindowExW            = user32.NewProc("FindWindowExW")
	kernel32                     = windows.NewLazySystemDLL("kernel32.dll")
	procGetApplicationUserModel  = kernel32.NewProc("GetApplicationUserModelId")
	versionDLL                   = windows.NewLazySystemDLL("version.dll")
	procGetFileVersionInfoSizeEx = versionDLL.NewProc("GetFileVersionInfoSizeExW")
	procGetFileVersionInfoEx     = versionDLL.NewProc("GetFileVersionInfoExW")
	coreWindowClass, _           = windows.UTF16PtrFromString("Windows.UI.Core.CoreWindow")
)

const frameHost = "applicationframehost.exe"

// Foreground, öndeki uygulamadır. Başlık okunmaz. Masaüstü ve görev çubuğu uygulama sayılmaz.
func Foreground() (f Front, ok bool) {
	h := rootOwner(uintptr(windows.GetForegroundWindow()))
	if h == 0 {
		return f, false
	}
	class := make([]uint16, 256)
	n, _ := windows.GetClassName(windows.HWND(h), &class[0], int32(len(class)))
	if c := windows.UTF16ToString(class[:max(n, 0)]); shellClasses[c] && c != "Windows.UI.Core.CoreWindow" {
		return f, false
	}
	var pid uint32
	if _, err := windows.GetWindowThreadProcessId(windows.HWND(h), &pid); err != nil || pid == 0 {
		return f, false
	}
	f.Exe = exePath(pid)
	if strings.HasSuffix(strings.ToLower(f.Exe), `\`+frameHost) {
		// Store uygulaması çerçevenin içindedir; çerçevenin dosyası bütün uygulamalarda aynıdır.
		f.Exe = ""
		if c, _, _ := procFindWindowExW.Call(h, 0, uintptr(unsafe.Pointer(coreWindowClass)), 0); c != 0 {
			var inner uint32
			if _, err := windows.GetWindowThreadProcessId(windows.HWND(c), &inner); err == nil && inner != 0 && inner != pid {
				pid, f.Exe = inner, exePath(inner)
			}
		}
	}
	f.Package = processAUMID(pid)
	shellcom.RunSTA(func() { f.AUMID = windowAUMID(h) })
	return f, f.Exe != "" || f.Package != "" || f.AUMID != ""
}

// processAUMID paketli uygulamanın kimliğidir; paketsizse "".
func processAUMID(pid uint32) string {
	p, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return ""
	}
	defer windows.CloseHandle(p)
	buf := make([]uint16, 256)
	n := uint32(len(buf))
	if r, _, _ := procGetApplicationUserModel.Call(uintptr(p), uintptr(unsafe.Pointer(&n)), uintptr(unsafe.Pointer(&buf[0]))); r != 0 {
		return ""
	}
	return windows.UTF16ToString(buf)
}

// ReadFileInfo dosyanın sürüm bilgisini okur. Dilden bağımsız bölüm istenir: kopyalanan sistem
// programının dil dosyası yanında olmaz, ötekinde değerler değişirdi.
func ReadFileInfo(exe string) (f FileInfo) {
	path, err := windows.UTF16PtrFromString(exe)
	if err != nil {
		return f
	}
	const neutral = 0x02 // FILE_VER_GET_NEUTRAL
	var zero uint32
	n, _, _ := procGetFileVersionInfoSizeEx.Call(neutral, uintptr(unsafe.Pointer(path)), uintptr(unsafe.Pointer(&zero)))
	if n == 0 || n > 1<<20 {
		return f
	}
	buf := make([]byte, n)
	if r, _, _ := procGetFileVersionInfoEx.Call(neutral, uintptr(unsafe.Pointer(path)), 0, n, uintptr(unsafe.Pointer(&buf[0]))); r == 0 {
		return f
	}
	var tr *[2]uint16
	var l uint32
	if windows.VerQueryValue(unsafe.Pointer(&buf[0]), `\VarFileInfo\Translation`, unsafe.Pointer(&tr), &l) != nil || l < 4 {
		return f
	}
	get := func(name string) string {
		var p *uint16
		var l uint32
		q := fmt.Sprintf(`\StringFileInfo\%04x%04x\%s`, tr[0], tr[1], name)
		if windows.VerQueryValue(unsafe.Pointer(&buf[0]), q, unsafe.Pointer(&p), &l) != nil || l == 0 {
			return ""
		}
		return windows.UTF16ToString(unsafe.Slice(p, l))
	}
	return FileInfo{Company: get("CompanyName"), Product: get("ProductName"), Original: get("OriginalFilename"),
		Internal: get("InternalName"), Description: get("FileDescription")}
}
