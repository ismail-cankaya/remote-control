package clipboard

import (
	"errors"
	"strings"
	"testing"
	"time"
	"unicode/utf16"
)

func TestSatırSonuVeKarakterler(t *testing.T) {
	const s = "Çağrı 🙂\nikinci\tsatır\n"
	u := toUTF16(s)
	if raw := string(utf16.Decode(u)); raw != "Çağrı 🙂\r\nikinci\tsatır\r\n\x00" {
		t.Fatalf("yazılan = %q", raw)
	}
	if got, err := fromUTF16(append(u, 'x', 'y')); err != nil || got != s {
		t.Fatalf("okunan = %q, %v", got, err)
	}
	if got, _ := fromUTF16([]uint16{'a', '\r', 'b', 0xD800}); got != "a\nb\uFFFD" {
		t.Fatalf("tek \\r ve yarım çift = %q", got)
	}
	if got := toUTF16("a\r\nb"); len(got) != 5 {
		t.Fatalf("\\r\\n ikilendi: %v", got)
	}
}

func TestSınır(t *testing.T) {
	if _, err := fromUTF16(toUTF16(strings.Repeat("a", MaxBytes))); err != nil {
		t.Fatal(err)
	}
	if _, err := fromUTF16(toUTF16(strings.Repeat("\n", MaxBytes))); err != nil {
		t.Fatalf("satır sonları: %v", err)
	}
	for _, s := range []string{strings.Repeat("a", MaxBytes+1), strings.Repeat("ş", MaxBytes/2+1), strings.Repeat("a", 3*MaxBytes)} {
		if _, err := fromUTF16(toUTF16(s)); !errors.Is(err, ErrTooLarge) {
			t.Fatalf("%d: %v", len(s), err)
		}
	}
}

func TestMeşgulPanoYinelenir(t *testing.T) {
	n, waited := 0, time.Duration(0)
	sleep := func(d time.Duration) { waited += d }
	if err := retryOpen(func() bool { n++; return n == 3 }, sleep); err != nil || n != 3 {
		t.Fatalf("n=%d err=%v", n, err)
	}
	waited = 0
	if err := retryOpen(func() bool { return false }, sleep); !errors.Is(err, ErrBusy) || waited > 1100*time.Millisecond {
		t.Fatalf("err=%v süre=%v", err, waited)
	}
}

type fakeSystem struct {
	gate  chan struct{}
	calls chan string
	image rawImage
	wrote rawImage // data: DIB, png: PNG de yazıldı
}

func (f *fakeSystem) writeImage(png, dib []byte, _ time.Time) error {
	f.wrote = rawImage{data: dib, png: len(png) > 0}
	return nil
}

func (f *fakeSystem) readImage() (rawImage, error) { return f.image, nil }

func (f *fakeSystem) read(bool) (Content, error) {
	f.calls <- "read"
	<-f.gate
	return Content{Text: "x"}, nil
}
func (f *fakeSystem) write(string, bool, time.Time) error { f.calls <- "write"; return nil }

func TestYanıtsızProgramBiriktirmez(t *testing.T) {
	f := &fakeSystem{gate: make(chan struct{}), calls: make(chan string, 10)}
	m := newManager(f, 30*time.Millisecond)
	if _, err := m.Get(false); !errors.Is(err, ErrBusy) {
		t.Fatalf("err = %v", err)
	}
	for range 3 {
		if err := m.Set("a", false); !errors.Is(err, ErrBusy) {
			t.Fatalf("err = %v", err)
		}
	}
	if len(f.calls) != 1 {
		t.Fatalf("%d çağrı", len(f.calls))
	}
	close(f.gate)
	m.timeout = 5 * time.Second
	if err := m.Set("a", false); err != nil {
		t.Fatalf("iş bitince: %v", err)
	}
}
