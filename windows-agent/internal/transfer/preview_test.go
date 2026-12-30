//go:build windows

package transfer

import (
	"bytes"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"io"
	"net/http"
	"net/url"
	"testing"
)

// photo sol üst köşesi kırmızı, gerisi mavi bir JPEG'dir; turn > 0 ise EXIF yönü eklenir.
func photo(t *testing.T, w, h, turn int) string {
	t.Helper()
	m := image.NewRGBA(image.Rect(0, 0, w, h))
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			c := color.RGBA{B: 255, A: 255}
			if x < w/2 && y < h/2 {
				c = color.RGBA{R: 255, A: 255}
			}
			m.SetRGBA(x, y, c)
		}
	}
	var b bytes.Buffer
	if err := jpeg.Encode(&b, m, nil); err != nil {
		t.Fatal(err)
	}
	if turn == 0 {
		return b.String()
	}
	tiff := []byte{'M', 'M', 0, 42, 0, 0, 0, 8, 0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, byte(turn), 0, 0, 0, 0, 0, 0}
	seg := append([]byte("Exif\x00\x00"), tiff...)
	out := []byte{0xFF, 0xD8, 0xFF, 0xE1, 0, byte(len(seg) + 2)}
	return string(append(append(out, seg...), b.Bytes()[2:]...))
}

func (e *env) preview(name, size string) (*http.Response, image.Image) {
	e.t.Helper()
	q := url.Values{"path": {name}}
	if size != "" {
		q.Set("size", size)
	}
	r := e.do("GET", "/files/preview", q, nil, nil)
	if r.StatusCode != 200 {
		return r, nil
	}
	data, err := io.ReadAll(r.Body)
	if err != nil {
		e.t.Fatal(err)
	}
	m, err := jpeg.Decode(bytes.NewReader(data))
	if err != nil {
		e.t.Fatal(err)
	}
	return r, m
}

func TestPreviewShrinks(t *testing.T) {
	e := newEnv(t, nil)
	p := e.file("tatil ğ.jpg", photo(t, 3000, 2000, 0))
	r, m := e.preview(p, "")
	if m == nil || m.Bounds().Dx() != 1280 || m.Bounds().Dy() != 853 {
		t.Fatalf("durum %d, %v", r.StatusCode, m)
	}
	if r.Header.Get("Image-Width") != "3000" || r.Header.Get("Image-Height") != "2000" {
		t.Fatalf("başlıklar %v", r.Header)
	}
	if _, m = e.preview(p, "300"); m.Bounds().Dx() != 300 {
		t.Fatal(m.Bounds())
	}
	// Küçük fotoğraf büyütülmez.
	if _, m = e.preview(e.file("k.jpg", photo(t, 90, 60, 0)), ""); m.Bounds().Dx() != 90 {
		t.Fatal(m.Bounds())
	}
}

// Yan çekilmiş fotoğraf doğru yönde gelir: kırmızı köşe EXIF yönüne göre yer değiştirir.
func TestPreviewOrientation(t *testing.T) {
	e := newEnv(t, nil)
	corners := map[int]image.Point{1: {0, 0}, 2: {1, 0}, 3: {1, 1}, 4: {0, 1}, 5: {0, 0}, 6: {1, 0}, 7: {1, 1}, 8: {0, 1}}
	for turn, want := range corners {
		r, m := e.preview(e.file("d.jpg", photo(t, 400, 200, turn)), "")
		w, h := m.Bounds().Dx(), m.Bounds().Dy()
		if (turn >= 5) != (w < h) || (turn >= 5) != (r.Header.Get("Image-Width") == "200") {
			t.Errorf("yön %d: %dx%d", turn, w, h)
		}
		for _, c := range []image.Point{{0, 0}, {1, 0}, {0, 1}, {1, 1}} {
			cr, _, _, _ := m.At(w/4+c.X*w/2, h/4+c.Y*h/2).RGBA()
			if (cr > 0x8000) != (c == want) {
				t.Errorf("yön %d köşe %v kırmızı=%v", turn, c, cr > 0x8000)
			}
		}
	}
}

func TestPreviewRefuses(t *testing.T) {
	e := newEnv(t, nil)
	clear := image.NewNRGBA(image.Rect(0, 0, 20, 20))
	var b bytes.Buffer
	_ = png.Encode(&b, clear)
	cases := []struct {
		path, size string
		want       int
	}{
		{e.file("saydam.png", b.String()), "", 415},
		{e.file("bozuk.jpg", photo(t, 300, 200, 0)[:200]), "", 415},
		{e.file("yazi.jpg", "merhaba"), "", 415},
		{e.file("a.jpg", photo(t, 30, 20, 0)), "9999", 400},
		{e.file(`Gizli\g.jpg`, photo(t, 30, 20, 0)), "", 403},
		{e.root + `\yok.jpg`, "", 404},
		{e.root, "", 400},
	}
	for _, c := range cases {
		if r, _ := e.preview(c.path, c.size); r.StatusCode != c.want {
			t.Errorf("%s: %d, beklenen %d", c.path, r.StatusCode, c.want)
		}
	}
	if r := e.do("GET", "/files/preview", url.Values{"path": {cases[3].path}}, nil, map[string]string{"Authorization": ""}); r.StatusCode != 401 {
		t.Error("eşleşmesiz", r.StatusCode)
	}
}

func BenchmarkPreview12MP(b *testing.B) {
	m := image.NewYCbCr(image.Rect(0, 0, 4000, 3000), image.YCbCrSubsampleRatio420)
	for i := range m.Y {
		m.Y[i] = uint8(i * 31 >> 4)
	}
	var j bytes.Buffer
	_ = jpeg.Encode(&j, m, nil)
	for i := 0; i < b.N; i++ {
		if _, _, _, err := shrink(bytes.NewReader(j.Bytes()), 1280); err != nil {
			b.Fatal(err)
		}
	}
}
