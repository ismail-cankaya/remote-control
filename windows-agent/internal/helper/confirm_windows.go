//go:build windows

package helper

import (
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
)

var procMessageBoxTimeoutW = modUser32.NewProc("MessageBoxTimeoutW")

const (
	mbYesNo         = 0x00000004
	mbIconWarning   = 0x00000030
	mbDefButton2    = 0x00000100
	mbSystemModal   = 0x00001000
	mbSetForeground = 0x00010000
	mbTopmost       = 0x00040000
	idYes           = 6
	mbTimedOut      = 32000
)

// ConfirmElevation, PC ekranında "Evet / Hayır" sorusu gösterir; varsayılan düğme Hayır.
// Süre dolarsa timedOut. Güvenli masaüstü (UAC sorusu) açıkken soru onun arkasında kalır.
func (o *WindowsOps) ConfirmElevation(viewer string, timeout time.Duration) (bool, bool, error) {
	who := viewer
	if who == "" {
		who = lang.T("Bağlı kumanda", "A connected controller")
	}
	return askYesNo(lang.T("Remote Control — yönetici kontrolü", "Remote Control — administrator control"), who+lang.T(
		" bu bilgisayarda yönetici kontrolü istiyor.\n\n"+
			"İzin verirseniz bu yayın boyunca UAC sorularını ve yönetici olarak çalışan pencereleri görebilir ve kullanabilir.\n\n"+
			"İzin veriyor musunuz?",
		" is asking for administrator control of this computer.\n\n"+
			"If you allow it, it can see and use UAC prompts and windows running as administrator during this stream.\n\n"+
			"Do you allow it?"), timeout)
}

// askYesNo en üstte, süreli bir "Evet / Hayır" sorusu gösterir; varsayılan düğme Hayır.
func askYesNo(title, body string, timeout time.Duration) (yes, timedOut bool, err error) {
	text, err := windows.UTF16PtrFromString(body)
	if err != nil {
		return false, false, err
	}
	caption, _ := windows.UTF16PtrFromString(title)
	r, _, callErr := procMessageBoxTimeoutW.Call(0, uintptr(unsafe.Pointer(text)), uintptr(unsafe.Pointer(caption)),
		mbYesNo|mbIconWarning|mbDefButton2|mbSystemModal|mbSetForeground|mbTopmost, 0, uintptr(timeout.Milliseconds()))
	switch r {
	case 0:
		return false, false, callErr
	case idYes:
		return true, false, nil
	case mbTimedOut:
		return false, true, nil
	}
	return false, false, nil
}
