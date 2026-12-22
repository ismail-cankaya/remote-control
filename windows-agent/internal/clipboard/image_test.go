package clipboard

import (
	"bytes"
	"encoding/binary"
	"errors"
	"hash/crc32"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"testing"
	"time"
)

// dib 2×2'lik görsel kurar: üst satır kırmızı, yeşil; alt satır mavi, beyaz.
func dib(bits int, topDown, fields bool) []byte {
	le := binary.LittleEndian
	b := make([]byte, 40)
	le.PutUint32(b, 40)
	le.PutUint32(b[4:], 2)
	h := int32(2)
	if topDown {
		h = -2
	}
	le.PutUint32(b[8:], uint32(h))
	le.PutUint16(b[12:], 1)
	le.PutUint16(b[14:], uint16(bits))
	if fields {
		le.PutUint32(b[16:], 3)
		for _, m := range []uint32{0xFF0000, 0xFF00, 0xFF} {
			b = le.AppendUint32(b, m)
		}
	}
	rows := [][][3]byte{{{0, 0, 255}, {0, 255, 0}}, {{255, 0, 0}, {255, 255, 255}}} // BGR
	if !topDown {
		rows[0], rows[1] = rows[1], rows[0]
	}
	for _, r := range rows {
		n := len(b)
		for _, p := range r {
			b = append(b, p[:]...)
			if bits == 32 {
				b = append(b, 0)
			}
		}
		for (len(b)-n)%4 != 0 {
			b = append(b, 0)
		}
	}
	return b
}

func TestDIBÇevirme(t *testing.T) {
	want := []color.NRGBA{{255, 0, 0, 255}, {0, 255, 0, 255}, {0, 0, 255, 255}, {255, 255, 255, 255}}
	for _, b := range [][]byte{dib(24, false, false), dib(32, false, false), dib(32, true, false), dib(32, false, true)} {
		out, err := dibToPNG(b)
		if err != nil {
			t.Fatal(err)
		}
		img, err := png.Decode(bytes.NewReader(out))
		if err != nil {
			t.Fatal(err)
		}
		for i, c := range want {
			if got := color.NRGBAModel.Convert(img.At(i%2, i/2)); got != c {
				t.Fatalf("piksel %d = %v, beklenen %v", i, got, c)
			}
		}
	}
	for name, change := range map[string]func([]byte) []byte{
		"kısa":     func(b []byte) []byte { return b[:20] },
		"eksik":    func(b []byte) []byte { return b[:len(b)-1] },
		"8 bit":    func(b []byte) []byte { b[14] = 8; return b },
		"boş":      func(b []byte) []byte { b[4] = 0; return b },
		"çok renk": func(b []byte) []byte { b[35] = 0xFF; return b },
	} {
		if _, err := dibToPNG(change(dib(24, false, false))); !errors.Is(err, ErrUnsupported) {
			t.Errorf("%s: %v", name, err)
		}
	}
	big := dib(24, false, false)
	binary.LittleEndian.PutUint32(big[4:], 1<<20)
	binary.LittleEndian.PutUint32(big[8:], 1<<20)
	if _, err := dibToPNG(big); !errors.Is(err, ErrTooLarge) {
		t.Errorf("büyük: %v", err)
	}
}

func TestGörselOkuma(t *testing.T) {
	f := &fakeSystem{calls: make(chan string, 10)}
	m := newManager(f, time.Second)
	if i, err := m.GetImage(); err != nil || i.PNG != nil {
		t.Fatalf("boş = %+v, %v", i, err)
	}
	f.image = rawImage{data: dib(24, false, false)}
	i, err := m.GetImage()
	if err != nil || len(i.PNG) == 0 {
		t.Fatal(err)
	}
	f.image = rawImage{data: i.PNG, png: true}
	if again, err := m.GetImage(); err != nil || !bytes.Equal(again.PNG, i.PNG) {
		t.Fatal("PNG değişti", err)
	}
	f.image = rawImage{data: []byte("PNG değil"), png: true}
	if _, err := m.GetImage(); !errors.Is(err, ErrUnsupported) {
		t.Fatal(err)
	}
	f.image = rawImage{sensitive: true}
	if i, err := m.GetImage(); err != nil || !i.Sensitive || i.PNG != nil {
		t.Fatalf("hassas = %+v, %v", i, err)
	}
}

func TestGörselYazma(t *testing.T) {
	f := &fakeSystem{calls: make(chan string, 10)}
	m := newManager(f, time.Second)
	src, err := dibToPNG(dib(24, false, false))
	if err != nil {
		t.Fatal(err)
	}
	if err := m.SetImage(src); err != nil || !f.wrote.png {
		t.Fatalf("png = %v, %v", f.wrote.png, err)
	}
	// Yazılan DIB geri okununca aynı görseldir.
	back, err := dibToPNG(f.wrote.data)
	if err != nil || !bytes.Equal(back, src) {
		t.Fatalf("gidiş dönüş farklı: %v", err)
	}
	img, _ := png.Decode(bytes.NewReader(src))
	var j bytes.Buffer
	if err := jpeg.Encode(&j, img, nil); err != nil {
		t.Fatal(err)
	}
	if err := m.SetImage(j.Bytes()); err != nil || f.wrote.png {
		t.Fatalf("jpeg = %v, %v", f.wrote.png, err)
	}
	clear := image.NewNRGBA(image.Rect(0, 0, 1, 1))
	if d := toDIB(clear); d[40] != 0xFF || d[41] != 0xFF || d[42] != 0xFF {
		t.Fatal("saydam yer beyaz değil")
	}
	for _, bad := range [][]byte{nil, []byte("görsel değil"), src[:len(src)/2]} {
		if err := m.SetImage(bad); !errors.Is(err, ErrUnsupported) {
			t.Errorf("bozuk: %v", err)
		}
	}
	// Küçük dosya, dev boyut: açılmadan reddedilir.
	bomb := bytes.Clone(src)
	binary.BigEndian.PutUint32(bomb[16:], 1<<20)
	binary.BigEndian.PutUint32(bomb[20:], 1<<20)
	binary.BigEndian.PutUint32(bomb[29:], crc32.ChecksumIEEE(bomb[12:29]))
	if err := m.SetImage(bomb); !errors.Is(err, ErrTooLarge) {
		t.Errorf("dev boyut: %v", err)
	}
}
