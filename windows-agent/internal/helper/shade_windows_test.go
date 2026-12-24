//go:build windows

package helper

import (
	"image"
	"image/color"
	"image/png"
	"io"
	"log/slog"
	"os"
	"testing"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	procCreateDesktopW = modUser32.NewProc("CreateDesktopW")
	procCloseDesktop   = modUser32.NewProc("CloseDesktop")
	procGetWindowRect  = modUser32.NewProc("GetWindowRect")
	procIsWindow       = modUser32.NewProc("IsWindow")
	procGetWindowLong  = modUser32.NewProc("GetWindowLongPtrW")
)

// Pencere görünmeyen bir masaüstünde açılır: bilgisayarın ekranı kararmaz.
func TestShadeWindowCoversMonitors(t *testing.T) {
	name, _ := windows.UTF16PtrFromString("rc-shade-test")
	desk, _, err := procCreateDesktopW.Call(uintptr(unsafe.Pointer(name)), 0, 0, 0, 0x10000000, 0)
	if desk == 0 {
		t.Skip("masaüstü açılamadı:", err)
	}
	defer procCloseDesktop.Call(desk)
	s := NewWindowsShade(slog.New(slog.NewTextHandler(io.Discard, nil)))
	s.desktop = windows.Handle(desk)
	if err := s.Show(ShadeView{Minutes: 120}); err != nil {
		t.Fatal(err)
	}
	hwnd := s.hwnd
	var got rect
	procGetWindowRect.Call(hwnd, uintptr(unsafe.Pointer(&got)))
	if want := virtualArea(monitors()); got != want || want.right == want.left {
		t.Errorf("pencere %v, monitörler %v", got, want)
	}
	if v, _, _ := procIsWindowVisible.Call(hwnd); v == 0 {
		t.Error("pencere görünmüyor")
	}
	if ex, _, _ := procGetWindowLong.Call(hwnd, ^uintptr(19)); ex&wsExTopmost == 0 { // GWL_EXSTYLE
		t.Error("pencere üstte değil")
	}
	// Alt+F4 kapatmaz.
	sendIndicator(hwnd, wmClose)
	if v, _, _ := procIsWindow.Call(hwnd); v == 0 {
		t.Fatal("kapatma iletisi pencereyi kapattı")
	}
	if err := s.Show(ShadeView{Minutes: 120}); err != nil || s.hwnd != hwnd {
		t.Error("aynı karartma pencereyi yeniden açtı")
	}
	s.Hide()
	if v, _, _ := procIsWindow.Call(hwnd); v != 0 {
		t.Fatal("pencere kapanmadı")
	}
	s.Hide()
}

// Farklı ölçekli iki monitörde yazı ve düğmeler her monitörün içinde kalır.
func TestShadeDraw(t *testing.T) {
	s := NewWindowsShade(slog.Default())
	list := []monitorArea{{rect{0, 0, 1280, 720}, 96}, {rect{-1080, -200, 0, 1000}, 144}}
	for i, v := range []ShadeView{{Minutes: 150}, {App: "Uzun adlı çok güzel bir oyun: Bölüm İki", Minutes: 45}} {
		all := virtualArea(list)
		w, h := int(all.right-all.left), int(all.bottom-all.top)
		dc, _, _ := procCreateCompatibleDC.Call(0)
		var bits unsafe.Pointer
		bi := bitmapInfoHeader{size: 40, width: int32(w), height: int32(-h), planes: 1, bits: 32}
		bmp, _, _ := procCreateDIBSection.Call(dc, uintptr(unsafe.Pointer(&bi)), 0, uintptr(unsafe.Pointer(&bits)), 0, 0)
		old, _, _ := procSelectObject.Call(dc, bmp)
		s.focus = i - 1
		hits := s.draw(dc, v, list)
		if len(hits) != 4 {
			t.Fatalf("düğme sayısı %d", len(hits))
		}
		for n, hit := range hits {
			m := list[n/2]
			if hit.left < m.left-all.left || hit.right > m.right-all.left || hit.top < m.top-all.top || hit.bottom > m.bottom-all.top {
				t.Errorf("düğme monitörden taştı: %v", hit)
			}
		}
		if dir := os.Getenv("RC_SHADE_PNG"); dir != "" {
			px := unsafe.Slice((*byte)(bits), w*h*4)
			img := image.NewRGBA(image.Rect(0, 0, w, h))
			for y := range h {
				for x := range w {
					o := (y*w + x) * 4
					img.Set(x, y, color.RGBA{px[o+2], px[o+1], px[o], 255})
				}
			}
			f, err := os.Create(dir + "/shade" + string(rune('0'+i)) + ".png")
			if err != nil {
				t.Fatal(err)
			}
			_ = png.Encode(f, img)
			f.Close()
		}
		procSelectObject.Call(dc, old)
		procDeleteObject.Call(bmp)
		procDeleteDC.Call(dc)
	}
}
