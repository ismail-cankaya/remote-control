//go:build windows

package helper

import (
	"testing"
	"unsafe"
)

// SHFILEOPSTRUCTW alan konumları (64 bit, shellapi.h doğal hizalama).
func TestSHFileOpStructLayout(t *testing.T) {
	if unsafe.Sizeof(uintptr(0)) != 8 {
		t.Skip("yalnız 64 bit")
	}
	var s shFileOpStruct
	got := []uintptr{
		unsafe.Offsetof(s.wFunc), unsafe.Offsetof(s.pFrom), unsafe.Offsetof(s.pTo),
		unsafe.Offsetof(s.fFlags), unsafe.Offsetof(s.fAnyOperationsAborted),
		unsafe.Offsetof(s.hNameMappings), unsafe.Offsetof(s.lpszProgressTitle), unsafe.Sizeof(s),
	}
	want := []uintptr{8, 16, 24, 32, 36, 40, 48, 56}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("düzen = %v, want %v", got, want)
		}
	}
}
