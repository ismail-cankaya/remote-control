// Package clipboard, oturumdaki kullanıcının panosundan düz metin okur ve yazar (ADR-0038).
// Metin hiçbir hata iletisine yazılmaz.
package clipboard

import (
	"errors"
	"strings"
	"time"
	"unicode/utf16"
)

// MaxBytes, aktarılabilen en uzun metindir (UTF-8, protocol/README.md §5.13).
const MaxBytes = 128 << 10

var (
	// ErrBusy: pano başka programda açık ya da önceki iş bitmedi.
	ErrBusy = errors.New("pano meşgul")
	// ErrTooLarge: metin sınırı aşıyor.
	ErrTooLarge = errors.New("pano metni çok uzun")
)

// Content, panonun durumudur. Sensitive ve Text boşsa: içerik hassas, okunmadı.
type Content struct {
	Text      string
	Sensitive bool
}

// system, işletim sisteminin panosudur; çağrılar engelleyebilir.
type system interface {
	read(allowSensitive bool) (Content, error)
	readImage() (rawImage, error)
	// writeImage, png boş olabilir; dib her programın anladığı biçimdir.
	writeImage(png, dib []byte, deadline time.Time) error
	// write deadline geçtiyse metni yazmaz: çağıran ErrBusy almıştır.
	write(text string, sensitive bool, deadline time.Time) error
}

// Manager pano işlerini tek sıraya koyar. Panonun sahibi olan program yanıt vermezse iş
// timeout sonunda bırakılır; o bitene dek yenileri ErrBusy alır (birikmez).
type Manager struct {
	sys     system
	slot    chan struct{}
	timeout time.Duration
}

func newManager(s system, timeout time.Duration) *Manager {
	return &Manager{sys: s, slot: make(chan struct{}, 1), timeout: timeout}
}

// Get panodaki metni okur. İçerik hassassa allowSensitive olmadan metni okumaz.
func (m *Manager) Get(allowSensitive bool) (Content, error) {
	return run(m, func() (Content, error) { return m.sys.read(allowSensitive) })
}

// Set metni panoya yazar.
func (m *Manager) Set(text string, sensitive bool) error {
	deadline := time.Now().Add(m.timeout)
	_, err := run(m, func() (struct{}, error) { return struct{}{}, m.sys.write(text, sensitive, deadline) })
	return err
}

func run[T any](m *Manager, f func() (T, error)) (T, error) {
	type result struct {
		v   T
		err error
	}
	var zero T
	t := time.NewTimer(m.timeout)
	defer t.Stop()
	select {
	case m.slot <- struct{}{}:
	case <-t.C:
		return zero, ErrBusy
	}
	done := make(chan result, 1)
	go func() {
		defer func() { <-m.slot }()
		v, err := f()
		done <- result{v, err}
	}()
	select {
	case r := <-done:
		return r.v, r.err
	case <-t.C:
		return zero, ErrBusy
	}
}

// fromUTF16 pano metnini ağdaki hâline çevirir: ilk NUL'da biter, satır sonu \n.
func fromUTF16(u []uint16) (string, error) {
	for i, c := range u {
		if c == 0 {
			u = u[:i]
			break
		}
	}
	// \r\n tek bayta iner, gerisi en az bir bayttır.
	if len(u) > 2*MaxBytes {
		return "", ErrTooLarge
	}
	s := strings.ReplaceAll(strings.ReplaceAll(string(utf16.Decode(u)), "\r\n", "\n"), "\r", "\n")
	if len(s) > MaxBytes {
		return "", ErrTooLarge
	}
	return s, nil
}

// toUTF16 metni pano biçimine çevirir: satır sonu \r\n, sonda NUL.
func toUTF16(s string) []uint16 {
	s = strings.ReplaceAll(strings.ReplaceAll(s, "\r\n", "\n"), "\n", "\r\n")
	return append(utf16.Encode([]rune(s)), 0)
}

// openDelays, pano başka programda açıkken denemeler arası beklemelerdir (toplam ~1 sn).
var openDelays = []time.Duration{
	10 * time.Millisecond, 20 * time.Millisecond, 40 * time.Millisecond, 80 * time.Millisecond,
	150 * time.Millisecond, 200 * time.Millisecond, 250 * time.Millisecond, 250 * time.Millisecond,
}

// retryOpen open true dönene dek dener; olmazsa ErrBusy.
func retryOpen(open func() bool, sleep func(time.Duration)) error {
	for i := 0; ; i++ {
		if open() {
			return nil
		}
		if i == len(openDelays) {
			return ErrBusy
		}
		sleep(openDelays[i])
	}
}
