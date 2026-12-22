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

// İşaret, kumandanın klavye kancasının kendi ajanımızın girişini yeniden yakalamasını önler.
func TestInputsCarryMark(t *testing.T) {
	m := mouse(mouseInput{})
	if got := (*mouseInput)(unsafe.Pointer(&m.u[0])).extra; got != 0x52434931 {
		t.Errorf("fare işareti = %#x", got)
	}
	k := keybd(keybdInput{})
	if got := (*keybdInput)(unsafe.Pointer(&k.u[0])).extra; got != 0x52434931 {
		t.Errorf("klavye işareti = %#x", got)
	}
}

func TestSideButtonFlags(t *testing.T) {
	cases := []struct {
		b           string
		down        bool
		flags, data uint32
	}{
		{"back", true, 0x0080, 1}, {"back", false, 0x0100, 1},
		{"forward", true, 0x0080, 2}, {"forward", false, 0x0100, 2},
		{"left", true, 0x0002, 0}, {"middle", false, 0x0040, 0},
	}
	for _, c := range cases {
		m, ok := buttonInput(c.b, c.down)
		if !ok || m.flags != c.flags || m.mouseData != c.data {
			t.Errorf("%s %v = %+v %v", c.b, c.down, m, ok)
		}
	}
	if _, ok := buttonInput("x1", true); ok {
		t.Error("tanınmayan düğme kabul edildi")
	}
}
