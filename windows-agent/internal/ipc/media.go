//go:build windows

package ipc

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"io"
	"os"
	"sync"
)

// Medya borusu çerçeve türleri (protocol/README.md §8.1).
const (
	MediaVideo byte = 0x01 // H.264 Annex-B baytları
	MediaEvent byte = 0x02 // yardımcı olayı, JSON {event, data}
)

// MaxMediaFrame, bir medya çerçevesinin en büyük yüküdür (1 MiB).
const MaxMediaFrame = 1 << 20

// MediaWriter, ekran yardımcısının medya borusuna yazar. Eşzamanlı kullanılabilir.
type MediaWriter struct {
	mu sync.Mutex
	w  io.Writer
	c  io.Closer
}

// NewMediaWriter, w üzerine çerçeve yazar (testler ve sahte uçlar için).
func NewMediaWriter(w io.Writer) *MediaWriter { return &MediaWriter{w: w} }

func (m *MediaWriter) frame(kind byte, p []byte) error {
	hdr := [5]byte{kind}
	binary.LittleEndian.PutUint32(hdr[1:], uint32(len(p)))
	if _, err := m.w.Write(hdr[:]); err != nil {
		return err
	}
	_, err := m.w.Write(p)
	return err
}

// WriteVideo H.264 baytlarını yazar; 1 MiB'tan büyükse bölünür (akış sıralıdır).
func (m *MediaWriter) WriteVideo(p []byte) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for len(p) > 0 {
		n := min(len(p), MaxMediaFrame)
		if err := m.frame(MediaVideo, p[:n]); err != nil {
			return err
		}
		p = p[n:]
	}
	return nil
}

// Write, io.Writer olarak WriteVideo'dur (yakalayıcı çıktısı doğrudan bağlanır).
func (m *MediaWriter) Write(p []byte) (int, error) {
	if err := m.WriteVideo(p); err != nil {
		return 0, err
	}
	return len(p), nil
}

// WriteEvent yardımcı olayı yazar.
func (m *MediaWriter) WriteEvent(name string, data any) error {
	b, err := json.Marshal(map[string]any{"event": name, "data": data})
	if err != nil {
		return err
	}
	if len(b) > MaxMediaFrame {
		return ErrFrameTooLarge
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.frame(MediaEvent, b)
}

// Close boruyu kapatır.
func (m *MediaWriter) Close() error {
	if m.c == nil {
		return nil
	}
	return m.c.Close()
}

// MediaReader, servis tarafında medya çerçevelerini okur.
type MediaReader struct {
	r io.Reader
	c io.Closer
}

// NewMediaReader, r'den çerçeve okur.
func NewMediaReader(r io.Reader) *MediaReader { return &MediaReader{r: r} }

// Next sıradaki çerçeveyi döner; 1 MiB'tan büyük çerçeve ErrFrameTooLarge.
func (m *MediaReader) Next() (byte, []byte, error) {
	var hdr [5]byte
	if _, err := io.ReadFull(m.r, hdr[:]); err != nil {
		return 0, nil, err
	}
	n := binary.LittleEndian.Uint32(hdr[1:])
	if n > MaxMediaFrame {
		return 0, nil, ErrFrameTooLarge
	}
	p := make([]byte, n)
	if _, err := io.ReadFull(m.r, p); err != nil {
		return 0, nil, err
	}
	return hdr[0], p, nil
}

// Close boruyu kapatır; bekleyen Next hata alır.
func (m *MediaReader) Close() error {
	if m.c == nil {
		return nil
	}
	return m.c.Close()
}

// MediaListener, medya borusunun servis ucudur.
type MediaListener struct{ l *Listener }

// ListenMedia, yalnız SYSTEM'e açık medya borusunu oluşturur.
func ListenMedia(name string) (*MediaListener, error) { return listenMedia(name, systemOnlySDDL) }

func listenMedia(name, sddl string) (*MediaListener, error) {
	l, err := listen(name, sddl)
	if err != nil {
		return nil, err
	}
	return &MediaListener{l: l}, nil
}

// Name boru adıdır.
func (m *MediaListener) Name() string { return m.l.Name() }

// Close, Accept'e geçmemiş boruyu kapatır.
func (m *MediaListener) Close() error { return m.l.Close() }

// Accept yardımcıyı bekler ve PID'ini doğrular.
func (m *MediaListener) Accept(ctx context.Context, expectPID uint32) (*MediaReader, error) {
	h, err := m.l.acceptHandle(ctx, expectPID)
	if err != nil {
		return nil, err
	}
	f := os.NewFile(uintptr(h), m.l.name)
	return &MediaReader{r: f, c: f}, nil
}

// DialMedia medya borusuna bağlanır ve sunucuyu checkServer ile doğrular.
func DialMedia(name string, checkServer func(ServerInfo) error) (*MediaWriter, error) {
	h, err := dialChecked(name, checkServer)
	if err != nil {
		return nil, err
	}
	f := os.NewFile(uintptr(h), name)
	return &MediaWriter{w: f, c: f}, nil
}
