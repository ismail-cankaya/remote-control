//go:build windows

package clipboard

import (
	"errors"
	"fmt"
	"runtime"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

// callTimeout, servisin 5 sn'lik yardımcı süresinin altındadır.
const callTimeout = 3 * time.Second

const (
	cfDIB         = 8 // Windows CF_BITMAP'ten kendisi de üretir
	cfUnicodeText = 13
	gmemMoveable  = 0x0002
	hwndMessage   = ^uintptr(2) // HWND_MESSAGE (-3)
)

var (
	user32   = windows.NewLazySystemDLL("user32.dll")
	kernel32 = windows.NewLazySystemDLL("kernel32.dll")

	procOpenClipboard              = user32.NewProc("OpenClipboard")
	procCloseClipboard             = user32.NewProc("CloseClipboard")
	procEmptyClipboard             = user32.NewProc("EmptyClipboard")
	procGetClipboardData           = user32.NewProc("GetClipboardData")
	procSetClipboardData           = user32.NewProc("SetClipboardData")
	procIsClipboardFormatAvailable = user32.NewProc("IsClipboardFormatAvailable")
	procRegisterClipboardFormat    = user32.NewProc("RegisterClipboardFormatW")
	procGetClipboardOwner          = user32.NewProc("GetClipboardOwner")
	procIsHungAppWindow            = user32.NewProc("IsHungAppWindow")
	procCreateWindowEx             = user32.NewProc("CreateWindowExW")
	procDestroyWindow              = user32.NewProc("DestroyWindow")

	procGlobalAlloc   = kernel32.NewProc("GlobalAlloc")
	procGlobalFree    = kernel32.NewProc("GlobalFree")
	procGlobalLock    = kernel32.NewProc("GlobalLock")
	procGlobalUnlock  = kernel32.NewProc("GlobalUnlock")
	procGlobalSize    = kernel32.NewProc("GlobalSize")
	procRtlMoveMemory = kernel32.NewProc("RtlMoveMemory")
)

// Hassas içerik işaretleri (Windows "Cloud Clipboard and Clipboard History Formats").
// İlkinin varlığı, diğer ikisinin 0 değeri "geçmişe / buluta alma" demektir.
const (
	fmtExclude = "ExcludeClipboardContentFromMonitorProcessing"
	fmtHistory = "CanIncludeInClipboardHistory"
	fmtCloud   = "CanUploadToCloudClipboard"
)

// fmtOwn, Remote Control'ün başka bir cihazdan alıp yazdığı içeriğin işaretidir: izleyici onu yeni
// bir kopyalama saymaz. Masaüstü uygulaması da aynı adı yazar (desktop-app/windows/runner/clipboard.cpp).
const fmtOwn = "RemoteControlClipboard"

// fmtPNG, tarayıcıların ve ekran alıntısının koyduğu sıkıştırılmış görseldir.
const fmtPNG = "PNG"

// New oturumdaki panonun yöneticisidir.
func New() *Manager { return newManager(winClipboard{}, callTimeout) }

type winClipboard struct{}

// with panoyu açar ve f'yi aynı iş parçacığında çalıştırır. Yazabilmek için panonun sahibi
// bir pencere olmalıdır; bunun için görünmez bir ileti penceresi açılır.
func with(f func() error) error {
	if ownerHung() {
		return ErrBusy
	}
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	class, _ := windows.UTF16PtrFromString("STATIC")
	hwnd, _, err := procCreateWindowEx.Call(0, uintptr(unsafe.Pointer(class)), 0, 0, 0, 0, 0, 0, hwndMessage, 0, 0, 0)
	if hwnd == 0 {
		return fmt.Errorf("pano penceresi: %w", err)
	}
	defer procDestroyWindow.Call(hwnd)
	if err := retryOpen(func() bool { r, _, _ := procOpenClipboard.Call(hwnd); return r != 0 }, time.Sleep); err != nil {
		return err
	}
	defer procCloseClipboard.Call()
	return f()
}

// ownerHung: panonun sahibi yanıt vermiyor. Böyle bir panoyu açıp veri beklemek onu bütün
// programlara kapatırdı.
func ownerHung() bool {
	owner, _, _ := procGetClipboardOwner.Call()
	if owner == 0 {
		return false
	}
	r, _, _ := procIsHungAppWindow.Call(owner)
	return r != 0
}

func format(name string) uintptr {
	p, _ := windows.UTF16PtrFromString(name)
	r, _, _ := procRegisterClipboardFormat.Call(uintptr(unsafe.Pointer(p)))
	return r
}

func available(f uintptr) bool {
	r, _, _ := procIsClipboardFormatAvailable.Call(f)
	return f != 0 && r != 0
}

// data biçimin en çok max baytını kopyalar; size bloğun tamamıdır.
func data(f uintptr, max int) (b []byte, size int, err error) {
	h, _, e := procGetClipboardData.Call(f)
	if h == 0 {
		return nil, 0, fmt.Errorf("GetClipboardData: %w", e)
	}
	n, _, _ := procGlobalSize.Call(h)
	p, _, e := procGlobalLock.Call(h)
	if p == 0 {
		return nil, 0, fmt.Errorf("GlobalLock: %w", e)
	}
	defer procGlobalUnlock.Call(h)
	b = make([]byte, min(int(n), max))
	if len(b) > 0 {
		procRtlMoveMemory.Call(uintptr(unsafe.Pointer(&b[0])), p, uintptr(len(b)))
	}
	return b, int(n), nil
}

// isSensitive pano açıkken çağrılır. Değeri okunamayan işaret hassas sayılır.
func isSensitive() bool {
	if available(format(fmtExclude)) {
		return true
	}
	for _, name := range []string{fmtHistory, fmtCloud} {
		f := format(name)
		if !available(f) {
			continue
		}
		b, _, err := data(f, 4)
		if err != nil || len(b) < 4 || b[0]|b[1]|b[2]|b[3] == 0 {
			return true
		}
	}
	return false
}

func (winClipboard) read(allowSensitive bool) (c Content, err error) {
	if !available(cfUnicodeText) {
		return Content{}, nil
	}
	err = with(func() error {
		if !available(cfUnicodeText) {
			return nil
		}
		c.Sensitive = isSensitive()
		if c.Sensitive && !allowSensitive {
			return nil
		}
		const max = 2 * (2*MaxBytes + 1) // fromUTF16'nın bakacağından bir birim fazlası
		b, _, err := data(cfUnicodeText, max)
		if err != nil {
			return err
		}
		u := make([]uint16, len(b)/2)
		for i := range u {
			u[i] = uint16(b[2*i]) | uint16(b[2*i+1])<<8
		}
		c.Text, err = fromUTF16(u)
		return err
	})
	if err != nil {
		return Content{}, err
	}
	if c.Text == "" && allowSensitive {
		c.Sensitive = false // boş metin: panoda aktarılacak bir şey yok
	}
	return c, nil
}

// readImage görseli olduğu gibi kopyalar: varsa PNG, yoksa DIB. Metin de varsa görsel sayılmaz
// (Word, Excel ikisini birden koyar).
func (winClipboard) readImage() (r rawImage, err error) {
	pngFormat := format(fmtPNG)
	has := func() bool { return !available(cfUnicodeText) && (available(pngFormat) || available(cfDIB)) }
	if !has() {
		return rawImage{}, nil
	}
	err = with(func() error {
		if !has() {
			return nil
		}
		if r.sensitive = isSensitive(); r.sensitive {
			return nil
		}
		f, max := uintptr(cfDIB), maxRaw
		if r.png = available(pngFormat); r.png {
			f, max = pngFormat, MaxImageBytes
		}
		b, size, err := data(f, max)
		if err != nil {
			return err
		}
		if size > max {
			return ErrTooLarge
		}
		r.data = b
		return nil
	})
	if err != nil {
		return rawImage{}, err
	}
	return r, nil
}

func put(f uintptr, b []byte) error {
	if f == 0 {
		return errors.New("pano biçimi kaydedilemedi")
	}
	h, _, e := procGlobalAlloc.Call(gmemMoveable, uintptr(len(b)))
	if h == 0 {
		return fmt.Errorf("GlobalAlloc: %w", e)
	}
	p, _, e := procGlobalLock.Call(h)
	if p == 0 {
		procGlobalFree.Call(h)
		return fmt.Errorf("GlobalLock: %w", e)
	}
	procRtlMoveMemory.Call(p, uintptr(unsafe.Pointer(&b[0])), uintptr(len(b)))
	procGlobalUnlock.Call(h)
	if r, _, e := procSetClipboardData.Call(f, h); r == 0 {
		procGlobalFree.Call(h)
		return fmt.Errorf("SetClipboardData: %w", e)
	}
	return nil // blok artık Windows'undur
}

func (winClipboard) write(text string, sensitive bool, deadline time.Time) error {
	u := toUTF16(text)
	b := make([]byte, 0, 2*len(u))
	for _, c := range u {
		b = append(b, byte(c), byte(c>>8))
	}
	return replace(deadline, func() error {
		if sensitive {
			for _, name := range []string{fmtExclude, fmtHistory, fmtCloud} {
				if err := put(format(name), make([]byte, 4)); err != nil {
					return err
				}
			}
		}
		return put(cfUnicodeText, b)
	})
}

func (winClipboard) writeImage(png, dib []byte, deadline time.Time) error {
	return replace(deadline, func() error {
		if len(png) > 0 {
			if err := put(format(fmtPNG), png); err != nil {
				return err
			}
		}
		return put(cfDIB, dib)
	})
}

// replace panoyu boşaltır, kendi işaretimizi koyar ve fill ile doldurur.
func replace(deadline time.Time, fill func() error) error {
	late := func() bool { return !time.Now().Before(deadline) }
	return with(func() (err error) {
		if late() {
			return ErrBusy
		}
		if r, _, e := procEmptyClipboard.Call(); r == 0 {
			return fmt.Errorf("EmptyClipboard: %w", e)
		}
		// Eski sahip burada bekletmiş olabilir; geciken içerik sonradan panoya düşmez.
		if late() {
			return ErrBusy
		}
		defer func() {
			if err != nil {
				procEmptyClipboard.Call() // yarım ya da işaretsiz içerik kalmasın
			}
		}()
		if err := put(format(fmtOwn), []byte{1}); err != nil {
			return err
		}
		return fill()
	})
}
