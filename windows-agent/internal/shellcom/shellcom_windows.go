//go:build windows

// Package shellcom, Windows kabuğunun COM arayüzleri için küçük yardımcılardır.
package shellcom

import (
	"fmt"
	"runtime"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

var procSendInput = windows.NewLazySystemDLL("user32.dll").NewProc("SendInput")

// AllowForeground boş bir fare girdisi gönderir: işlem "son girdiyi alan" olur ve Windows'un
// odak kilidi kalkar. İmleç oynamaz, tuşa basılmaz. Gerçek Windows'ta denenmedi.
func AllowForeground() {
	var in [40]byte // INPUT{type: INPUT_MOUSE}, hareket yok
	procSendInput.Call(1, uintptr(unsafe.Pointer(&in[0])), uintptr(len(in)))
}

var procPropVariantClear = windows.NewLazySystemDLL("ole32.dll").NewProc("PropVariantClear")

// Obj, bir COM nesnesidir (en çok 32 metotluk vtable).
type Obj struct{ vtbl *[32]uintptr }

// HRESULT, başarısız COM çağrısının kodudur.
type HRESULT uint32

func (h HRESULT) Error() string { return fmt.Sprintf("HRESULT %#x", uint32(h)) }

// Call, vtable'daki idx. metodu çağırır. İşaretçi argümanlar çağrı boyunca canlı kalır.
//
//go:uintptrescapes
func (o *Obj) Call(idx int, args ...uintptr) error {
	r, _, _ := syscall.SyscallN(o.vtbl[idx], append([]uintptr{uintptr(unsafe.Pointer(o))}, args...)...)
	return Check(r)
}

// Release nesneyi bırakır; nil güvenlidir.
func (o *Obj) Release() {
	if o != nil {
		syscall.SyscallN(o.vtbl[2], uintptr(unsafe.Pointer(o)))
	}
}

// Check, HRESULT dönen çağrının sonucunu hataya çevirir.
func Check(r uintptr) error {
	if int32(r) < 0 {
		return HRESULT(uint32(r))
	}
	return nil
}

// GUID metinden okunur; sabitler içindir.
func GUID(s string) windows.GUID {
	g, err := windows.GUIDFromString(s)
	if err != nil {
		panic(err)
	}
	return g
}

// RunSTA fn'yi kendi COM iş parçacığında çalıştırır ve bitmesini bekler.
func RunSTA(fn func()) {
	done := make(chan struct{})
	go func() {
		defer close(done)
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		if err := windows.CoInitializeEx(0, windows.COINIT_APARTMENTTHREADED|windows.COINIT_DISABLE_OLE1DDE); err == nil {
			defer windows.CoUninitialize()
		}
		fn()
	}()
	<-done
}

// PropertyKey, PROPERTYKEY yapısıdır.
type PropertyKey struct {
	FmtID windows.GUID
	PID   uint32
}

// KeyAppUserModelID: System.AppUserModel.ID.
var KeyAppUserModelID = PropertyKey{GUID("{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}"), 5}

type propVariant struct {
	vt  uint16
	_   [3]uint16
	str *uint16
	_   uintptr
}

// StoreString, IPropertyStore'dan metin okur; yoksa "".
func StoreString(store *Obj, key PropertyKey) string {
	const vtLPWSTR = 31
	const getValue = 5
	var v propVariant
	if store.Call(getValue, uintptr(unsafe.Pointer(&key)), uintptr(unsafe.Pointer(&v))) != nil {
		return ""
	}
	defer procPropVariantClear.Call(uintptr(unsafe.Pointer(&v)))
	if v.vt != vtLPWSTR || v.str == nil {
		return ""
	}
	return windows.UTF16PtrToString(v.str)
}

// TakeString, kabuğun ayırdığı metni okur ve belleğini bırakır.
func TakeString(p *uint16) string {
	if p == nil {
		return ""
	}
	defer windows.CoTaskMemFree(unsafe.Pointer(p))
	return windows.UTF16PtrToString(p)
}
