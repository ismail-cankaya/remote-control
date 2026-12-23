package bluetooth

import (
	"io"
	"net"
)

// conn, engelleyen bir akışa süre (deadline) desteği verir: uygulama ucu net.Pipe'tır,
// iki kopyalayıcı onu akışa bağlar. Yazma, bayt akışa verilmeye başlayınca döner.
type conn struct {
	net.Conn
	local, remote net.Addr
}

func (c *conn) LocalAddr() net.Addr  { return c.local }
func (c *conn) RemoteAddr() net.Addr { return c.remote }

func newConn(s io.ReadWriteCloser, local, remote net.Addr) net.Conn {
	app, wire := net.Pipe()
	pump := func(dst io.Writer, src io.Reader) {
		b := make([]byte, 16<<10)
		for {
			n, err := src.Read(b)
			if n > 0 {
				if _, werr := dst.Write(b[:n]); werr != nil {
					break
				}
			}
			if err != nil || n == 0 {
				break
			}
		}
		// Bir yön bitince bağlantı biter: üstteki protokol yarım kapanma kullanmaz.
		_ = s.Close()
		_ = wire.Close()
	}
	go pump(s, wire)
	go pump(wire, s)
	return &conn{Conn: app, local: local, remote: remote}
}
