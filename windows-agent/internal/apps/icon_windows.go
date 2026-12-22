//go:build windows

package apps

import (
	"bytes"
	"errors"
	"image"
	"image/png"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/shellcom"
)

// IconSize, simgenin piksel kenarıdır.
const IconSize = 48

var (
	gdi32            = windows.NewLazySystemDLL("gdi32.dll")
	procGetObjectW   = gdi32.NewProc("GetObjectW")
	procGetDIBits    = gdi32.NewProc("GetDIBits")
	procDeleteObject = gdi32.NewProc("DeleteObject")
	procCreateDC     = gdi32.NewProc("CreateCompatibleDC")
	procDeleteDC     = gdi32.NewProc("DeleteDC")

	iidShellItemImageFactory = shellcom.GUID("{BCC18B79-BA16-442F-80C4-8A59C30C463B}")
)

// Icon, uygulamanın 48×48 PNG simgesini döner. shellcom.RunSTA içinde çağrılır.
func Icon(a App) ([]byte, error) {
	path := a.Icon
	if path == "" && a.Source == SourceSteam {
		path = steamIcon(strings.TrimPrefix(a.ID, SourceSteam+":"))
	}
	if path == "" && a.Source == SourceStart {
		path = a.Open
	}
	if path == "" {
		return nil, errors.New("simge dosyası yok")
	}
	f, err := shellItem(path, &iidShellItemImageFactory)
	if err != nil {
		return nil, err
	}
	defer f.Release()
	const (
		getImage     = 3
		siigIconOnly = 0x4
	)
	size := uintptr(IconSize) | uintptr(IconSize)<<32 // SIZE değerle geçer (tek yazmaç)
	var bmp uintptr
	if err := f.Call(getImage, size, siigIconOnly, uintptr(unsafe.Pointer(&bmp))); err != nil {
		return nil, err
	}
	defer procDeleteObject.Call(bmp)
	return bitmapPNG(bmp)
}

type gdiBitmap struct {
	typ, width, height, widthBytes int32
	planes, bitsPixel              uint16
	bits                           uintptr
}

type bitmapInfoHeader struct {
	size          uint32
	width, height int32
	planes, bpp   uint16
	compression   uint32
	sizeImage     uint32
	xppm, yppm    int32
	used, import_ uint32
}

func bitmapPNG(bmp uintptr) ([]byte, error) {
	var bm gdiBitmap
	if n, _, _ := procGetObjectW.Call(bmp, unsafe.Sizeof(bm), uintptr(unsafe.Pointer(&bm))); n == 0 {
		return nil, errors.New("GetObject")
	}
	w, h := int(bm.width), int(bm.height)
	if w <= 0 || h <= 0 || w > 256 || h > 256 {
		return nil, errors.New("simge boyutu geçersiz")
	}
	hdr := struct {
		bitmapInfoHeader
		masks [4]uint32
	}{bitmapInfoHeader: bitmapInfoHeader{width: int32(w), height: int32(-h), planes: 1, bpp: 32}}
	hdr.size = uint32(unsafe.Sizeof(hdr.bitmapInfoHeader))
	dc, _, _ := procCreateDC.Call(0)
	if dc == 0 {
		return nil, errors.New("CreateCompatibleDC")
	}
	defer procDeleteDC.Call(dc)
	px := make([]byte, w*h*4)
	if n, _, _ := procGetDIBits.Call(dc, bmp, 0, uintptr(h), uintptr(unsafe.Pointer(&px[0])), uintptr(unsafe.Pointer(&hdr)), 0); int(n) != h {
		return nil, errors.New("GetDIBits")
	}
	return encodeBGRA(px, w, h)
}

// encodeBGRA, önceden çarpılmış BGRA pikselleri PNG'ye çevirir. Saydamlık bilgisi hiç yoksa
// (eski simgeler) resim opak sayılır.
func encodeBGRA(px []byte, w, h int) ([]byte, error) {
	opaque := true
	for i := 3; i < len(px); i += 4 {
		if px[i] != 0 {
			opaque = false
			break
		}
	}
	img := image.NewRGBA(image.Rect(0, 0, w, h)) // RGBA: önceden çarpılmış
	for i := 0; i < len(px); i += 4 {
		b, g, r, a := px[i], px[i+1], px[i+2], px[i+3]
		if opaque {
			a = 255
		}
		img.Pix[i], img.Pix[i+1], img.Pix[i+2], img.Pix[i+3] = min(r, a), min(g, a), min(b, a), a
	}
	var out bytes.Buffer
	if err := png.Encode(&out, img); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}
