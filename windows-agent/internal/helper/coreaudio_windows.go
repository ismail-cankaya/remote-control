//go:build windows

package helper

import (
	"fmt"
	"math"
	"runtime"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	procCoCreateInstance = windows.NewLazySystemDLL("ole32.dll").NewProc("CoCreateInstance")

	clsidMMDeviceEnumerator = mustGUID("{BCDE0395-E52F-467C-8E3D-C4579291692E}")
	iidIMMDeviceEnumerator  = mustGUID("{A95664D2-9614-4F35-A746-DE8DB63617E6}")
	iidIAudioEndpointVolume = mustGUID("{5CDF2C82-841E-4546-9722-0CF74078229A}")
)

const (
	clsctxAll = 0x17
	eRender   = 0
	eConsole  = 0

	// vtable sıraları (IUnknown 0-2 dahil)
	enumGetDefaultAudioEndpoint = 4
	deviceActivate              = 3
	volSetMasterScalar          = 7
	volGetMasterScalar          = 9
	volSetMute                  = 14
	volGetMute                  = 15
	unkRelease                  = 2
)

func mustGUID(s string) windows.GUID {
	g, err := windows.GUIDFromString(s)
	if err != nil {
		panic(err)
	}
	return g
}

type comObj struct{ vtbl *[32]uintptr }

func (o *comObj) call(idx int, args ...uintptr) error {
	r, _, _ := syscall.SyscallN(o.vtbl[idx], append([]uintptr{uintptr(unsafe.Pointer(o))}, args...)...)
	if int32(r) < 0 {
		return fmt.Errorf("HRESULT %#x", uint32(r))
	}
	return nil
}

func (o *comObj) release() {
	if o != nil {
		syscall.SyscallN(o.vtbl[unkRelease], uintptr(unsafe.Pointer(o)))
	}
}

// coreAudio, varsayılan çıkış aygıtının ana ses denetimidir. COM çağrıları
// tek, kilitli bir OS iş parçacığında yapılır.
type coreAudio struct {
	jobs chan func()
}

func newCoreAudio() *coreAudio {
	a := &coreAudio{jobs: make(chan func())}
	ready := make(chan struct{})
	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		_ = windows.CoInitializeEx(0, windows.COINIT_MULTITHREADED)
		defer windows.CoUninitialize()
		close(ready)
		for job := range a.jobs {
			job()
		}
	}()
	<-ready
	return a
}

func (a *coreAudio) close() { close(a.jobs) }

func (a *coreAudio) withVolume(fn func(vol *comObj) error) error {
	return a.with(&iidIAudioEndpointVolume, fn)
}

// with, her çağrıda varsayılan aygıtı yeniden alır (aygıt değişmiş olabilir).
func (a *coreAudio) with(iid *windows.GUID, fn func(o *comObj) error) error {
	errc := make(chan error, 1)
	a.jobs <- func() {
		var enum, dev, vol *comObj
		r, _, _ := procCoCreateInstance.Call(uintptr(unsafe.Pointer(&clsidMMDeviceEnumerator)), 0, clsctxAll,
			uintptr(unsafe.Pointer(&iidIMMDeviceEnumerator)), uintptr(unsafe.Pointer(&enum)))
		if int32(r) < 0 {
			errc <- fmt.Errorf("CoCreateInstance: HRESULT %#x", uint32(r))
			return
		}
		defer enum.release()
		if err := enum.call(enumGetDefaultAudioEndpoint, eRender, eConsole, uintptr(unsafe.Pointer(&dev))); err != nil {
			errc <- fmt.Errorf("GetDefaultAudioEndpoint: %w", err)
			return
		}
		defer dev.release()
		if err := dev.call(deviceActivate, uintptr(unsafe.Pointer(iid)), clsctxAll, 0, uintptr(unsafe.Pointer(&vol))); err != nil {
			errc <- fmt.Errorf("Activate: %w", err)
			return
		}
		defer vol.release()
		errc <- fn(vol)
	}
	return <-errc
}

func (a *coreAudio) scalar() (float32, error) {
	var level float32
	err := a.withVolume(func(v *comObj) error { return v.call(volGetMasterScalar, uintptr(unsafe.Pointer(&level))) })
	return level, err
}

// setScalar: Windows x64 çağrı kuralında float ikinci argüman XMM1'de
// beklenir; Go'nun SyscallN'i ilk dört argümanı XMM yazmaçlarına da kopyalar.
func (a *coreAudio) setScalar(level float32) error {
	return a.withVolume(func(v *comObj) error {
		return v.call(volSetMasterScalar, uintptr(math.Float32bits(level)), 0)
	})
}

func (a *coreAudio) muted() (bool, error) {
	var m int32
	err := a.withVolume(func(v *comObj) error { return v.call(volGetMute, uintptr(unsafe.Pointer(&m))) })
	return m != 0, err
}

func (a *coreAudio) setMuted(m bool) error {
	var b uintptr
	if m {
		b = 1
	}
	return a.withVolume(func(v *comObj) error { return v.call(volSetMute, b, 0) })
}
