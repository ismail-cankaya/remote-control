//go:build windows

package input

import (
	"testing"
	"unsafe"
)

// INPUT düzeni amd64'te 40 bayt; birleşim 8. bayttan başlar. Gerçek SendInput çağrılmaz.
func TestInputLayout(t *testing.T) {
	if s := unsafe.Sizeof(winInput{}); s != 40 {
		t.Fatalf("INPUT = %d bayt", s)
	}
	if s := unsafe.Sizeof(mouseInput{}); s > 32 {
		t.Fatalf("MOUSEINPUT = %d bayt", s)
	}
	if s := unsafe.Sizeof(keybdInput{}); s > 32 {
		t.Fatalf("KEYBDINPUT = %d bayt", s)
	}
	in := keybd(keybdInput{vk: 0x41, scan: 0x1E, flags: 8})
	if in.typ != inputKeyboard || in.u[0] != 0x41 || in.u[2] != 0x1E || in.u[4] != 8 {
		t.Fatalf("klavye birleşimi = %v", in.u[:8])
	}
	m := mouse(mouseInput{dx: 1, dy: 2, mouseData: 120, flags: mouseeventfWheel})
	if m.typ != inputMouse || m.u[0] != 1 || m.u[4] != 2 || m.u[8] != 120 || m.u[13] != 0x08 {
		t.Fatalf("fare birleşimi = %v", m.u[:16])
	}
}
