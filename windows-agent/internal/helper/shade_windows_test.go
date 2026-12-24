//go:build windows

package helper

import (
	"context"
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
	if _, err := s.Show(ShadeView{Minutes: 120}); err != nil {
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
	// "Ek süre iste": istek sonraki çağrıyla bir kez iletilir, pencere aynı kalır.
	s.press(hwnd, shadeAsk)
	for i, want := range []bool{true, false} {
		if asked, err := s.Show(ShadeView{Minutes: 120, Ask: []string{"", "pending"}[i]}); err != nil || s.hwnd != hwnd || asked != want {
			t.Errorf("%d: istek %v, %v", i, asked, err)
		}
	}
	if s.view.Ask != "pending" {
		t.Error("istek ekranda yazmıyor")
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
	for i, v := range []ShadeView{{Minutes: 150}, {App: "Uzun adlı çok güzel bir oyun: Bölüm İki", Minutes: 45, Ask: "pending"}} {
		all := virtualArea(list)
		w, h := int(all.right-all.left), int(all.bottom-all.top)
		dc, save := testBitmap(t, w, h)
		s.focus = i - 1
		hits := s.draw(dc, v, list)
		if len(hits) != 6-2*i {
			t.Fatalf("düğme sayısı %d", len(hits))
		}
		for n, hit := range hits {
			m := list[n/(3-i)]
			if hit.left < m.left-all.left || hit.right > m.right-all.left || hit.top < m.top-all.top || hit.bottom > m.bottom-all.top {
				t.Errorf("düğme monitörden taştı: %v", hit)
			}
		}
		save("shade" + string(rune('0'+i)))
	}
}

// Parola kutusu ve seçimler küçük ekranda da taşmaz (ADR-0070).
func TestShadeDrawPassword(t *testing.T) {
	list := []monitorArea{{rect{0, 0, 1366, 768}, 96}}
	for i, r := range []ShadeReply{{}, {State: "wrong", Left: 2}, {State: "wait", Seconds: 299}, {State: "choose"}} {
		s := NewWindowsShade(slog.Default())
		s.pad.wait(context.Background(), r, 0)
		for _, c := range "gizli" {
			if i != 2 {
				s.pad.key(uint16(c))
			}
		}
		v := ShadeView{Minutes: 150, Hours: true, Until: "07:00", Password: "windows", Account: `PC\ismail`}
		s.focus = 0
		dc, save := testBitmap(t, 1366, 768)
		hits := s.draw(dc, v, list)
		if len(hits) != 5 {
			t.Fatalf("%d: düğme sayısı %d", i, len(hits))
		}
		for _, h := range hits {
			if h.top < 0 || h.bottom > 768 {
				t.Errorf("%d: düğme taştı %v", i, h)
			}
		}
		save("pad" + string(rune('0'+i)))
	}
}

// Uyarıdaki düğme bir kez basılır ve istek bir kez iletilir.
func TestNoticeAskButton(t *testing.T) {
	b := &WindowsBalance{title: "Süre azalıyor", ask: 7,
		body: "Bugünkü bilgisayar sürenizin bitmesine 10 dakika kaldı. Süre dolunca ekran kilitlenir; işinizi kaydedin."}
	dc, save := testBitmap(t, 700, 400)
	h := b.draw(dc, dpiScale()(380), true)
	save("notice")
	r := b.button
	if r.right <= r.left || int(r.bottom) > h {
		t.Fatalf("düğme %v, yükseklik %d", r, h)
	}
	at := func(x, y int32) uintptr { return uintptr(uint32(uint16(x)) | uint32(uint16(y))<<16) }
	if b.press(at(r.left-2, r.top+2)) || b.Asked() != 0 {
		t.Error("düğme dışı istek oldu")
	}
	if !b.press(at(r.left+2, r.top+2)) || b.Asked() != 7 || b.Asked() != 0 {
		t.Error("istek bir kez iletilmedi")
	}
	if b.press(at(r.left+2, r.top+2)) {
		t.Error("düğme iki kez basıldı")
	}
}

// testBitmap bellekte çizim alanı açar; save RC_SHADE_PNG klasörüne resim yazar.
func testBitmap(t *testing.T, w, h int) (dc uintptr, save func(name string)) {
	t.Helper()
	dc, _, _ = procCreateCompatibleDC.Call(0)
	var bits unsafe.Pointer
	bi := bitmapInfoHeader{size: 40, width: int32(w), height: int32(-h), planes: 1, bits: 32}
	bmp, _, _ := procCreateDIBSection.Call(dc, uintptr(unsafe.Pointer(&bi)), 0, uintptr(unsafe.Pointer(&bits)), 0, 0)
	if bmp == 0 {
		t.Fatal("bellek resmi açılamadı")
	}
	old, _, _ := procSelectObject.Call(dc, bmp)
	t.Cleanup(func() {
		procSelectObject.Call(dc, old)
		procDeleteObject.Call(bmp)
		procDeleteDC.Call(dc)
	})
	return dc, func(name string) {
		dir := os.Getenv("RC_SHADE_PNG")
		if dir == "" {
			return
		}
		px := unsafe.Slice((*byte)(bits), w*h*4)
		img := image.NewRGBA(image.Rect(0, 0, w, h))
		for y := range h {
			for x := range w {
				o := (y*w + x) * 4
				img.Set(x, y, color.RGBA{px[o+2], px[o+1], px[o], 255})
			}
		}
		f, err := os.Create(dir + "/" + name + ".png")
		if err != nil {
			t.Fatal(err)
		}
		defer f.Close()
		_ = png.Encode(f, img)
	}
}
