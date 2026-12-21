//go:build windows

package screenhelper

import (
	"fmt"
	"unsafe"

	"golang.org/x/sys/windows"
)

// Ekran düzeni teşhisi (tıklama kayması incelemesi): bütün ekran kartlarının çıkışları, her
// monitörün etkin DPI'ı, sürecin DPI farkındalığı, sanal ekran ve imleç konumu.

var (
	shcore                                  = windows.NewLazySystemDLL("shcore.dll")
	procGetDpiForMonitor                    = shcore.NewProc("GetDpiForMonitor")
	procGetSystemMetrics                    = user32.NewProc("GetSystemMetrics")
	procGetPhysicalCursorPos                = user32.NewProc("GetPhysicalCursorPos")
	procGetThreadDpiAwarenessContext        = user32.NewProc("GetThreadDpiAwarenessContext")
	procGetAwarenessFromDpiAwarenessContext = user32.NewProc("GetAwarenessFromDpiAwarenessContext")
	procGetSystemMetricsForDpi              = user32.NewProc("GetSystemMetricsForDpi")
)

// dxgiAdapterDesc1, DXGI_ADAPTER_DESC1'dir (amd64).
type dxgiAdapterDesc1 struct {
	Description           [128]uint16
	VendorID              uint32
	DeviceID              uint32
	SubSysID              uint32
	Revision              uint32
	DedicatedVideoMemory  uintptr
	DedicatedSystemMemory uintptr
	SharedSystemMemory    uintptr
	LuidLow               uint32
	LuidHigh              int32
	Flags                 uint32
}

type point struct{ X, Y int32 }

func sysMetric(i uintptr) int32 {
	r, _, _ := procGetSystemMetrics.Call(i)
	return int32(r)
}

// PhysicalCursor, imlecin fiziksel piksel konumudur.
func PhysicalCursor() (x, y int, ok bool) {
	var p point
	if r, _, _ := procGetPhysicalCursorPos.Call(uintptr(unsafe.Pointer(&p))); r == 0 {
		return 0, 0, false
	}
	return int(p.X), int(p.Y), true
}

// DisplayDiagnostics, teşhis satırlarını döner; okunamayan parçalar satırda hata olarak yazılır.
func DisplayDiagnostics() []string {
	var out []string
	awareness := int32(-1)
	if procGetThreadDpiAwarenessContext.Find() == nil {
		ctx, _, _ := procGetThreadDpiAwarenessContext.Call()
		r, _, _ := procGetAwarenessFromDpiAwarenessContext.Call(ctx)
		awareness = int32(r)
	}
	out = append(out, fmt.Sprintf("dpiAwareness=%d (0 unaware, 1 system, 2 per-monitor) virtualScreen=%d,%d %dx%d primary=%dx%d",
		awareness, sysMetric(76), sysMetric(77), sysMetric(78), sysMetric(79), sysMetric(0), sysMetric(1)))
	if procGetSystemMetricsForDpi.Find() == nil {
		r, _, _ := procGetSystemMetricsForDpi.Call(78, 96)
		out = append(out, fmt.Sprintf("virtualScreenWidth@96dpi=%d", int32(r)))
	}
	var p point
	if r, _, _ := procGetCursorPos.Call(uintptr(unsafe.Pointer(&p))); r != 0 {
		if x, y, ok := PhysicalCursor(); ok {
			out = append(out, fmt.Sprintf("cursor=%d,%d physicalCursor=%d,%d", p.X, p.Y, x, y))
		}
	}

	var factory *comObj
	if hr, _, _ := procCreateDXGIFactory1.Call(uintptr(unsafe.Pointer(&iidIDXGIFactory1)), uintptr(unsafe.Pointer(&factory))); hr != 0 {
		return append(out, fmt.Sprintf("CreateDXGIFactory1: %#x", hr))
	}
	defer comRelease(factory)
	for a := 0; ; a++ {
		var adapter *comObj
		hr := comCall(factory, 12, uintptr(a), uintptr(unsafe.Pointer(&adapter))) // EnumAdapters1
		if uint32(hr) == dxgiErrorNotFound {
			break
		}
		if hr != 0 {
			out = append(out, fmt.Sprintf("EnumAdapters1(%d): %#x", a, hr))
			break
		}
		var ad dxgiAdapterDesc1
		if hr := comCall(adapter, 10, uintptr(unsafe.Pointer(&ad))); hr == 0 { // GetDesc1
			out = append(out, fmt.Sprintf("adapter %d %q vendor=%#04x device=%#04x flags=%#x",
				a, windows.UTF16ToString(ad.Description[:]), ad.VendorID, ad.DeviceID, ad.Flags))
		} else {
			out = append(out, fmt.Sprintf("adapter %d GetDesc1: %#x", a, hr))
		}
		for o := 0; ; o++ {
			var output *comObj
			hr := comCall(adapter, 7, uintptr(o), uintptr(unsafe.Pointer(&output))) // EnumOutputs
			if uint32(hr) == dxgiErrorNotFound {
				break
			}
			if hr != 0 {
				out = append(out, fmt.Sprintf("  EnumOutputs(%d): %#x", o, hr))
				break
			}
			var d dxgiOutputDesc
			hr = comCall(output, 7, uintptr(unsafe.Pointer(&d))) // GetDesc
			comRelease(output)
			if hr != 0 {
				out = append(out, fmt.Sprintf("  output %d GetDesc: %#x", o, hr))
				continue
			}
			dpi := "?"
			var dx, dy uint32
			if procGetDpiForMonitor.Find() == nil {
				if r, _, _ := procGetDpiForMonitor.Call(d.Monitor, 0, uintptr(unsafe.Pointer(&dx)), uintptr(unsafe.Pointer(&dy))); r == 0 {
					dpi = fmt.Sprintf("%d (%d%%)", dx, dx*100/96)
				}
			}
			out = append(out, fmt.Sprintf("  output %d %s rect=%d,%d %dx%d attached=%v rotation=%d dpi=%s",
				o, windows.UTF16ToString(d.DeviceName[:]), d.Left, d.Top, d.Right-d.Left, d.Bottom-d.Top,
				d.AttachedToDesktop != 0, d.Rotation, dpi))
		}
		comRelease(adapter)
	}
	return out
}
