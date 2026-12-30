package transfer

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"image"
	"image/color"
	"image/jpeg"
	_ "image/png"
	"io"
	"net/http"
	"os"
	"strconv"

	"remotecontrol/windows-agent/internal/protocol"
)

const (
	previewDefault = 1280
	previewMax     = 2048
	// previewPixels, açılacak en büyük fotoğraf: üstü belleği doldurur.
	previewPixels = 60_000_000
)

var errNoPreview = errors.New("küçük hali çıkarılamaz")

// preview fotoğrafın küçük halini JPEG olarak verir (ADR-0104). Asıl boyu
// Image-Width ve Image-Height başlıklarındadır; döndürme uygulanmıştır.
func (h *Handler) preview(w http.ResponseWriter, r *http.Request) {
	p, err := h.fs.Resolve(r.URL.Query().Get("path"), false)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	f, err := os.Open(p)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil {
		writeFsErr(w, err)
		return
	}
	if fi.IsDir() {
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Klasörün küçük hali yok")
		return
	}
	size := previewDefault
	if s := r.URL.Query().Get("size"); s != "" {
		size, err = strconv.Atoi(s)
		if err != nil || size < 64 || size > previewMax {
			writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz boyut")
			return
		}
	}
	// Büyük fotoğraf çok bellek ister: aynı anda bir tane.
	select {
	case h.previewing <- struct{}{}:
		defer func() { <-h.previewing }()
	case <-r.Context().Done():
		return
	}
	data, width, height, err := shrink(f, size)
	if err != nil {
		writeErr(w, http.StatusUnsupportedMediaType, protocol.CodeUnavailable, "Küçük hali çıkarılamadı")
		return
	}
	hd := w.Header()
	hd.Set("Content-Type", "image/jpeg")
	hd.Set("Content-Length", strconv.Itoa(len(data)))
	hd.Set("Image-Width", strconv.Itoa(width))
	hd.Set("Image-Height", strconv.Itoa(height))
	_, _ = w.Write(data)
}

// shrink fotoğrafı uzun kenarı en çok max olacak biçimde küçültür; asıl boyunu da döner.
func shrink(f io.ReadSeeker, max int) (data []byte, width, height int, err error) {
	defer func() {
		// Bozuk dosya çözücüyü düşürürse istek düşsün, servis değil.
		if v := recover(); v != nil {
			err = fmt.Errorf("%w: %v", errNoPreview, v)
		}
	}()
	cfg, kind, err := image.DecodeConfig(bufio.NewReader(f))
	if err != nil {
		return nil, 0, 0, err
	}
	if cfg.Width <= 0 || cfg.Height <= 0 || cfg.Width*cfg.Height > previewPixels {
		return nil, 0, 0, errNoPreview
	}
	turn := 1
	if kind == "jpeg" {
		if _, err = f.Seek(0, io.SeekStart); err != nil {
			return nil, 0, 0, err
		}
		turn = orientation(bufio.NewReader(f))
	}
	if _, err = f.Seek(0, io.SeekStart); err != nil {
		return nil, 0, 0, err
	}
	src, _, err := image.Decode(bufio.NewReader(f))
	if err != nil {
		return nil, 0, 0, err
	}
	// Saydam resim JPEG'e sığmaz: küçük hali yanlış görünürdü.
	if o, ok := src.(interface{ Opaque() bool }); !ok || !o.Opaque() {
		return nil, 0, 0, errNoPreview
	}
	var b bytes.Buffer
	if err = jpeg.Encode(&b, scaled(src, max, turn), &jpeg.Options{Quality: 80}); err != nil {
		return nil, 0, 0, err
	}
	width, height = cfg.Width, cfg.Height
	if turn >= 5 {
		width, height = height, width
	}
	return b.Bytes(), width, height, nil
}

// scaled küçültür ve EXIF yönünü uygular; her nokta kaynağın dört yerinden ortalanır.
func scaled(src image.Image, max, turn int) *image.RGBA {
	r := src.Bounds()
	sw, sh := r.Dx(), r.Dy()
	w, h := sw, sh
	if long := maxInt(sw, sh); long > max {
		w, h = maxInt(1, sw*max/long), maxInt(1, sh*max/long)
	}
	at := func(x, y int) color.RGBA {
		c, _ := color.RGBAModel.Convert(src.At(x, y)).(color.RGBA)
		return c
	}
	if y, ok := src.(*image.YCbCr); ok { // fotoğrafların hemen hepsi
		at = func(px, py int) color.RGBA {
			i, j := y.YOffset(px, py), y.COffset(px, py)
			cr, cg, cb := color.YCbCrToRGB(y.Y[i], y.Cb[j], y.Cr[j])
			return color.RGBA{R: cr, G: cg, B: cb, A: 255}
		}
	}
	dw, dh := w, h
	if turn >= 5 {
		dw, dh = h, w
	}
	dst := image.NewRGBA(image.Rect(0, 0, dw, dh))
	for y := 0; y < h; y++ {
		y0, y1 := r.Min.Y+(4*y+1)*sh/(4*h), r.Min.Y+(4*y+3)*sh/(4*h)
		for x := 0; x < w; x++ {
			x0, x1 := r.Min.X+(4*x+1)*sw/(4*w), r.Min.X+(4*x+3)*sw/(4*w)
			a, b, c, d := at(x0, y0), at(x1, y0), at(x0, y1), at(x1, y1)
			dx, dy := x, y
			switch turn {
			case 2:
				dx = w - 1 - x
			case 3:
				dx, dy = w-1-x, h-1-y
			case 4:
				dy = h - 1 - y
			case 5:
				dx, dy = y, x
			case 6:
				dx, dy = h-1-y, x
			case 7:
				dx, dy = h-1-y, w-1-x
			case 8:
				dx, dy = y, w-1-x
			}
			o := dst.PixOffset(dx, dy)
			dst.Pix[o] = avg(a.R, b.R, c.R, d.R)
			dst.Pix[o+1] = avg(a.G, b.G, c.G, d.G)
			dst.Pix[o+2] = avg(a.B, b.B, c.B, d.B)
			dst.Pix[o+3] = 255
		}
	}
	return dst
}

func avg(a, b, c, d uint8) uint8 { return uint8((int(a) + int(b) + int(c) + int(d) + 2) / 4) }

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

// orientation JPEG'in EXIF yönünü okur (1–8); yoksa ya da bozuksa 1.
func orientation(r io.Reader) int {
	var b [4]byte
	if _, err := io.ReadFull(r, b[:2]); err != nil || b[0] != 0xFF || b[1] != 0xD8 {
		return 1
	}
	for {
		if _, err := io.ReadFull(r, b[:]); err != nil || b[0] != 0xFF || b[1] == 0xDA {
			return 1
		}
		n := int(binary.BigEndian.Uint16(b[2:])) - 2
		if n < 0 {
			return 1
		}
		seg := make([]byte, n)
		if _, err := io.ReadFull(r, seg); err != nil {
			return 1
		}
		if b[1] == 0xE1 && bytes.HasPrefix(seg, []byte("Exif\x00\x00")) {
			return tiffOrientation(seg[6:])
		}
	}
}

func tiffOrientation(t []byte) int {
	if len(t) < 8 {
		return 1
	}
	var o binary.ByteOrder = binary.LittleEndian
	if t[0] == 'M' {
		o = binary.BigEndian
	}
	at := int64(o.Uint32(t[4:]))
	if at+2 > int64(len(t)) {
		return 1
	}
	n := int64(o.Uint16(t[at:]))
	for i := int64(0); i < n; i++ {
		e := at + 2 + i*12
		if e+12 > int64(len(t)) {
			return 1
		}
		if o.Uint16(t[e:]) == 0x0112 {
			if v := int(o.Uint16(t[e+8:])); v >= 1 && v <= 8 {
				return v
			}
			return 1
		}
	}
	return 1
}
