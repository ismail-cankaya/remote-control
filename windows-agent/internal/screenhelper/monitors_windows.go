//go:build windows

package screenhelper

import (
	"fmt"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	dxgi                   = windows.NewLazySystemDLL("dxgi.dll")
	procCreateDXGIFactory1 = dxgi.NewProc("CreateDXGIFactory1")
	iidIDXGIFactory1       = windows.GUID{Data1: 0x770aae78, Data2: 0xf26f, Data3: 0x4dba, Data4: [8]byte{0xa8, 0x29, 0x25, 0x3c, 0x83, 0xd1, 0xb3, 0x87}}
)

const dxgiErrorNotFound = 0x887A0002

// dxgiOutputDesc, DXGI_OUTPUT_DESC'tir (amd64, 96 bayt).
type dxgiOutputDesc struct {
	DeviceName        [32]uint16
	Left, Top         int32
	Right, Bottom     int32
	AttachedToDesktop int32
	Rotation          uint32
	Monitor           uintptr
}

// comObj, bir COM arayüz işaretçisinin gösterdiği yapıdır (ilk alan vtable).
type comObj struct{ vtbl *[64]uintptr }

// comCall, COM nesnesinin vtable'ındaki i. yöntemi çağırır.
func comCall(obj *comObj, i int, args ...uintptr) uintptr {
	r, _, _ := syscall.SyscallN(obj.vtbl[i], append([]uintptr{uintptr(unsafe.Pointer(obj))}, args...)...)
	return r
}

func comRelease(obj *comObj) { comCall(obj, 2) }

// DXGIMonitors, ilk ekran kartının çıkışlarını sırasıyla döner: index, ffmpeg ddagrab
// output_idx ile aynıdır (ddagrab varsayılan aygıtın, yani ilk bağdaştırıcının çıkışlarını
// numaralar). Koordinatlar süreç DPI farkındaysa fiziksel pikseldir.
func DXGIMonitors() ([]Monitor, error) {
	var factory *comObj
	if hr, _, _ := procCreateDXGIFactory1.Call(uintptr(unsafe.Pointer(&iidIDXGIFactory1)), uintptr(unsafe.Pointer(&factory))); hr != 0 {
		return nil, fmt.Errorf("CreateDXGIFactory1: %#x", hr)
	}
	defer comRelease(factory)
	var adapter *comObj
	if hr := comCall(factory, 12, 0, uintptr(unsafe.Pointer(&adapter))); hr != 0 { // EnumAdapters1(0)
		return nil, fmt.Errorf("EnumAdapters1: %#x", hr)
	}
	defer comRelease(adapter)
	out := []Monitor{}
	for i := 0; ; i++ {
		var output *comObj
		hr := comCall(adapter, 7, uintptr(i), uintptr(unsafe.Pointer(&output))) // EnumOutputs
		if uint32(hr) == dxgiErrorNotFound {
			break
		}
		if hr != 0 {
			return nil, fmt.Errorf("EnumOutputs(%d): %#x", i, hr)
		}
		var d dxgiOutputDesc
		hr = comCall(output, 7, uintptr(unsafe.Pointer(&d))) // GetDesc
		comRelease(output)
		if hr != 0 {
			return nil, fmt.Errorf("GetDesc(%d): %#x", i, hr)
		}
		out = append(out, Monitor{
			Index:   i,
			Name:    windows.UTF16ToString(d.DeviceName[:]),
			X:       int(d.Left),
			Y:       int(d.Top),
			Width:   int(d.Right - d.Left),
			Height:  int(d.Bottom - d.Top),
			Primary: d.Left == 0 && d.Top == 0,
		})
	}
	return out, nil
}
