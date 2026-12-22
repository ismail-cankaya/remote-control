package clipboard

import (
	"bytes"
	"encoding/binary"
	"errors"
	"image"
	"image/draw"
	_ "image/jpeg"
	"image/png"
	"time"
)

const (
	// MaxImageBytes, aktarılabilen en büyük görseldir (ADR-0053).
	MaxImageBytes = 16 << 20
	// maxPixels açılmış görselin sınırıdır (8K ekran): sıkıştırılmış küçük bir dosya belleği
	// doldurmasın.
	maxPixels = 7680 * 4320
	// maxRaw, sıkıştırılmamış pano görselinin sınırıdır.
	maxRaw = 4*maxPixels + 4096
)

// ErrUnsupported: panodaki görselin türü tanınmıyor.
var ErrUnsupported = errors.New("görsel türü desteklenmiyor")

// Image, panodaki görseldir. PNG boşsa görsel yoktur ya da içerik hassastır.
type Image struct {
	PNG       []byte
	Sensitive bool
}

// rawImage, panodan okunan ham görseldir: PNG ya da başlıklı DIB.
type rawImage struct {
	data      []byte
	png       bool
	sensitive bool
}

// GetImage panodaki görseli PNG olarak okur; hassas işaretliyse okumaz. Çevirme pano
// bırakıldıktan sonra yapılır.
func (m *Manager) GetImage() (Image, error) {
	raw, err := run(m, m.sys.readImage)
	if err != nil || len(raw.data) == 0 {
		return Image{Sensitive: raw.sensitive}, err
	}
	b := raw.data
	if raw.png {
		c, err := png.DecodeConfig(bytes.NewReader(b))
		if err != nil {
			return Image{}, ErrUnsupported
		}
		if c.Width*c.Height > maxPixels {
			return Image{}, ErrTooLarge
		}
	} else if b, err = dibToPNG(b); err != nil {
		return Image{}, err
	}
	if len(b) > MaxImageBytes {
		return Image{}, ErrTooLarge
	}
	return Image{PNG: b}, nil
}

// SetImage PNG ya da JPEG'i panoya yazar. Açılamayan görsel ErrUnsupported verir.
func (m *Manager) SetImage(b []byte) error {
	c, kind, err := image.DecodeConfig(bytes.NewReader(b))
	if err != nil || c.Width <= 0 || c.Height <= 0 {
		return ErrUnsupported
	}
	if len(b) > MaxImageBytes || c.Width > maxPixels || c.Height > maxPixels || c.Width*c.Height > maxPixels {
		return ErrTooLarge
	}
	img, _, err := image.Decode(bytes.NewReader(b))
	if err != nil {
		return ErrUnsupported
	}
	if kind != "png" {
		b = nil // JPEG yalnız açılmış hâliyle gider: konum gibi ek bilgileri taşınmaz
	}
	dib := toDIB(img)
	deadline := time.Now().Add(m.timeout)
	_, err = run(m, func() (struct{}, error) { return struct{}{}, m.sys.writeImage(b, dib, deadline) })
	return err
}

// toDIB 32 bitlik CF_DIB kurar; saydam yerler beyaz olur.
func toDIB(src image.Image) []byte {
	r := src.Bounds()
	w, h := r.Dx(), r.Dy()
	flat := image.NewRGBA(image.Rect(0, 0, w, h))
	draw.Draw(flat, flat.Rect, image.White, image.Point{}, draw.Src)
	draw.Draw(flat, flat.Rect, src, r.Min, draw.Over)
	le := binary.LittleEndian
	b := make([]byte, 40+4*w*h)
	le.PutUint32(b, 40)
	le.PutUint32(b[4:], uint32(w))
	le.PutUint32(b[8:], uint32(h)) // artı: alt satırdan başlar
	le.PutUint16(b[12:], 1)
	le.PutUint16(b[14:], 32)
	le.PutUint32(b[20:], uint32(4*w*h))
	for y := range h {
		s, d := flat.Pix[y*flat.Stride:], b[40+(h-1-y)*4*w:]
		for x := range w {
			d[4*x], d[4*x+1], d[4*x+2] = s[4*x+2], s[4*x+1], s[4*x]
		}
	}
	return b
}

const (
	biRGB       = 0
	biBitfields = 3
)

// dibToPNG, CF_DIB bloğunu (BITMAPINFOHEADER ve pikseller) PNG'ye çevirir. 24 ve 32 bit
// desteklenir; ekran görüntüsü ve tarayıcılar bunları verir. Saydamlık yok sayılır: CF_DIB'de
// anlamı belirsizdir.
func dibToPNG(b []byte) ([]byte, error) {
	if len(b) < 40 {
		return nil, ErrUnsupported
	}
	le := binary.LittleEndian
	size := int64(le.Uint32(b))
	w, h := int64(int32(le.Uint32(b[4:]))), int64(int32(le.Uint32(b[8:])))
	bits, comp, colors := int64(le.Uint16(b[14:])), le.Uint32(b[16:]), int64(le.Uint32(b[32:]))
	topDown := h < 0
	if topDown {
		h = -h
	}
	if size < 40 || w <= 0 || h <= 0 || colors > 256 || (bits != 24 && bits != 32) ||
		(comp != biRGB && (comp != biBitfields || bits != 32)) {
		return nil, ErrUnsupported
	}
	if w > maxPixels || h > maxPixels || w*h > maxPixels {
		return nil, ErrTooLarge
	}
	offset := size + 4*colors
	if comp == biBitfields {
		if size == 40 {
			offset += 12 // maskeler başlıktan sonra durur
		}
		// Maskelerin yeri iki durumda da aynıdır; yalnız olağan BGRX sırası.
		if len(b) < 52 || le.Uint32(b[40:]) != 0xFF0000 || le.Uint32(b[44:]) != 0xFF00 || le.Uint32(b[48:]) != 0xFF {
			return nil, ErrUnsupported
		}
	}
	stride := (w*bits + 31) / 32 * 4
	if offset+stride*h > int64(len(b)) {
		return nil, ErrUnsupported
	}
	img := image.NewNRGBA(image.Rect(0, 0, int(w), int(h)))
	step := int(bits / 8)
	for y := range int(h) {
		row := y
		if !topDown {
			row = int(h) - 1 - y
		}
		src := b[int(offset)+row*int(stride):]
		dst := img.Pix[y*img.Stride:]
		for x := range int(w) {
			s, d := src[x*step:x*step+3], dst[x*4:x*4+4]
			d[0], d[1], d[2], d[3] = s[2], s[1], s[0], 0xFF
		}
	}
	var out bytes.Buffer
	if err := (&png.Encoder{CompressionLevel: png.BestSpeed}).Encode(&out, img); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}
