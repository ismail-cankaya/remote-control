//go:build windows

package screenhelper

import (
	"testing"
	"unsafe"
)

func TestOutputDescLayout(t *testing.T) {
	if s := unsafe.Sizeof(dxgiOutputDesc{}); s != 96 {
		t.Fatalf("DXGI_OUTPUT_DESC = %d bayt", s)
	}
	if o := unsafe.Offsetof(dxgiOutputDesc{}.Monitor); o != 88 {
		t.Fatalf("Monitor ofseti = %d", o)
	}
}

func TestIsSecureDesktop(t *testing.T) {
	for name, want := range map[string]bool{"Winlogon": true, "winlogon": true, "Screen-saver": true, "Default": false} {
		if IsSecureDesktop(name) != want {
			t.Errorf("%s", name)
		}
	}
}

// Salt okuma: monitör listesi ve giriş masaüstü adı (sistemi değiştirmez).
func TestReadOnlyWindowsQueries(t *testing.T) {
	ms, err := DXGIMonitors()
	if err != nil {
		t.Skipf("DXGI yok: %v", err)
	}
	t.Logf("monitörler: %+v", ms)
	name, secure := (&WinDesktops{}).Current()
	t.Logf("masaüstü: %s güvenli=%v; SYSTEM=%v; yükseltilmiş ön plan=%v", name, secure, IsSystem(), WinGate{}.ForegroundElevated())
	t.Logf("imleç altında yükseltilmiş=%v", WinGate{}.CursorElevated())
}
