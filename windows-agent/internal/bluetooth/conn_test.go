package bluetooth

import (
	"bytes"
	"errors"
	"io"
	"net"
	"os"
	"testing"
	"time"
	"unsafe"
)

func pair() (net.Conn, net.Conn) {
	a, b := net.Pipe()
	return newConn(a, Addr(1), Addr(0xC0FFEE000002)), b
}

func TestAktarimVeKapanis(t *testing.T) {
	c, far := pair()
	data := bytes.Repeat([]byte("bluetooth"), 9000)
	go func() { _, _ = c.Write(data); _ = c.Close() }()
	got, err := io.ReadAll(far)
	if err != nil || !bytes.Equal(got, data) {
		t.Fatalf("kapanmadan önce yazılan gelmedi: %d bayt, %v", len(got), err)
	}
	if c.RemoteAddr().String() != "C0:FF:EE:00:00:02" || c.RemoteAddr().Network() != "bluetooth" {
		t.Fatal(c.RemoteAddr())
	}
}

func TestSureVeKopma(t *testing.T) {
	c, far := pair()
	_ = c.SetReadDeadline(time.Now().Add(20 * time.Millisecond))
	if _, err := c.Read(make([]byte, 1)); !errors.Is(err, os.ErrDeadlineExceeded) {
		t.Fatal(err)
	}
	// Süre dolması bağlantıyı bozmaz.
	_ = c.SetReadDeadline(time.Time{})
	go func() { _, _ = far.Write([]byte{7}) }()
	b := make([]byte, 1)
	if _, err := io.ReadFull(c, b); err != nil || b[0] != 7 {
		t.Fatal(b, err)
	}
	_ = far.Close()
	if _, err := c.Read(b); err != io.EOF {
		t.Fatal(err)
	}
}

func TestYapiBoyutlari(t *testing.T) {
	// Windows başlıklarındaki 64 bit boyutlar.
	if a, b := unsafe.Sizeof(querySet{}), unsafe.Sizeof(csaddrInfo{}); a != 120 || b != 40 {
		t.Fatal(a, b)
	}
}
