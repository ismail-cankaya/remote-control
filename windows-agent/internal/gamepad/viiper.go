package gamepad

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"sync"
	"time"
)

// ErrNoSession: VIIPER kullanıcının oturumunda çalışır; PC'de oturum açık değil.
var ErrNoSession = errors.New("gamepad: kullanıcı oturumu yok")

const (
	viiperCallTimeout  = 15 * time.Second // kolun Windows'a takılması saniyeler sürebilir
	viiperCloseTimeout = 2 * time.Second
	viiperWriteTimeout = time.Second
	viiperMaxReply     = 64 << 10
	viiperReportLen    = 20
)

// ViiperServer, çalışan VIIPER sunucusunun yerel adresleridir.
type ViiperServer struct {
	API string `json:"api"`
	USB string `json:"usb"`
}

// Viiper, ayrı süreçteki VIIPER sunucusuyla belgelenmiş TCP arayüzünden konuşur. Kitaplığına
// bağlanılmaz, kaynağından kod alınmaz (ADR-0040 §6).
type Viiper struct {
	// Ensure, sunucuyu gerekirse kullanıcı oturumunda başlatır. Kurulu değilse ErrDriverMissing.
	Ensure func(ctx context.Context) (ViiperServer, error)
	// LocalIPs, bu bilgisayarın ağ adresleridir; nil → bütün IPv4 arayüzleri.
	LocalIPs func() []net.IP
}

func (v *Viiper) Name() string { return "viiper" }

func (v *Viiper) Probe(ctx context.Context) error {
	_, err := v.server(ctx)
	return err
}

func (v *Viiper) server(ctx context.Context) (ViiperServer, error) {
	s, err := v.Ensure(ctx)
	if err != nil {
		return s, err
	}
	for _, a := range []string{s.API, s.USB} {
		host, _, err := net.SplitHostPort(a)
		if err != nil || !net.ParseIP(host).IsLoopback() {
			return s, fmt.Errorf("gamepad: VIIPER adresi yerel değil: %q", a)
		}
	}
	if v.exposed(ctx, s) {
		return s, ErrExposed
	}
	var pong struct {
		Server string `json:"server"`
	}
	if err := viiperCall(ctx, s.API, "ping", &pong); err != nil {
		return s, err
	}
	if pong.Server != "VIIPER" {
		return s, fmt.Errorf("gamepad: %s adresindeki sunucu VIIPER değil", s.API)
	}
	return s, nil
}

// exposed, sunucunun kapılarına bu bilgisayarın ağ adreslerinden ulaşılıp ulaşılmadığıdır.
func (v *Viiper) exposed(ctx context.Context, s ViiperServer) bool {
	ips := v.LocalIPs
	if ips == nil {
		ips = localIPv4
	}
	ctx, cancel := context.WithTimeout(ctx, 300*time.Millisecond)
	defer cancel()
	found := make(chan bool)
	n := 0
	for _, ip := range ips() {
		for _, a := range []string{s.API, s.USB} {
			_, port, _ := net.SplitHostPort(a)
			n++
			go func() {
				c, err := (&net.Dialer{}).DialContext(ctx, "tcp4", net.JoinHostPort(ip.String(), port))
				if err == nil {
					c.Close()
				}
				found <- err == nil
			}()
		}
	}
	res := false
	for range n {
		if <-found {
			res = true
		}
	}
	return res
}

func localIPv4() []net.IP {
	addrs, _ := net.InterfaceAddrs()
	var out []net.IP
	for _, a := range addrs {
		if n, ok := a.(*net.IPNet); ok && !n.IP.IsLoopback() && n.IP.To4() != nil {
			out = append(out, n.IP)
		}
	}
	return out
}

func viiperDial(ctx context.Context, addr, line string) (net.Conn, error) {
	c, err := (&net.Dialer{}).DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, err
	}
	_ = c.SetWriteDeadline(time.Now().Add(viiperWriteTimeout))
	if _, err := c.Write(append([]byte(line), 0)); err != nil {
		c.Close()
		return nil, err
	}
	return c, nil
}

// viiperCall tek isteği gönderir: satır NUL ile biter, yanıt bağlantı kapanınca tamdır.
func viiperCall(ctx context.Context, addr, line string, out any) error {
	ctx, cancel := context.WithTimeout(ctx, viiperCallTimeout)
	defer cancel()
	c, err := viiperDial(ctx, addr, line)
	if err != nil {
		return fmt.Errorf("gamepad: VIIPER: %w", err)
	}
	defer c.Close()
	defer context.AfterFunc(ctx, func() { c.Close() })()
	b, err := io.ReadAll(io.LimitReader(c, viiperMaxReply))
	if err != nil {
		return fmt.Errorf("gamepad: VIIPER yanıtı: %w", errors.Join(ctx.Err(), err))
	}
	b = bytes.TrimRight(b, "\x00\r\n ")
	if len(b) == 0 && out == nil {
		return nil
	}
	var e struct {
		Status int    `json:"status"`
		Title  string `json:"title"`
		Detail string `json:"detail"`
	}
	if err := json.Unmarshal(b, &e); err != nil {
		return fmt.Errorf("gamepad: VIIPER yanıtı çözülemedi: %w", err)
	}
	if e.Status >= 400 {
		return fmt.Errorf("gamepad: VIIPER %d %s: %s", e.Status, e.Title, e.Detail)
	}
	if out == nil {
		return nil
	}
	return json.Unmarshal(b, out)
}

// Open yeni bir sanal veri yolu açar, ona Xbox 360 kolu takar ve kolun akışını başlatır.
func (v *Viiper) Open(ctx context.Context) (Pad, error) {
	s, err := v.server(ctx)
	if err != nil {
		return nil, err
	}
	var bus struct {
		BusID *int `json:"busId"`
	}
	if err := viiperCall(ctx, s.API, "bus/create", &bus); err != nil {
		return nil, err
	}
	if bus.BusID == nil {
		return nil, errors.New("gamepad: VIIPER busId vermedi")
	}
	p := &viiperPad{api: s.API, bus: *bus.BusID, rumble: make(chan Rumble, 1)}
	var dev struct {
		DevID string `json:"devId"`
	}
	if err := viiperCall(ctx, s.API, fmt.Sprintf(`bus/%d/add {"type":"xbox360"}`, p.bus), &dev); err != nil {
		p.remove()
		return nil, err
	}
	p.dev = dev.DevID
	p.c, err = viiperDial(ctx, s.API, fmt.Sprintf("bus/%d/%s", p.bus, p.dev))
	if err != nil {
		p.remove()
		return nil, err
	}
	go p.read()
	return p, nil
}

type viiperPad struct {
	api       string
	bus       int
	dev       string
	c         net.Conn
	rumble    chan Rumble
	closeOnce sync.Once
}

func (p *viiperPad) Player() int           { return 0 }
func (p *viiperPad) Rumble() <-chan Rumble { return p.rumble }

func (p *viiperPad) read() {
	defer close(p.rumble)
	var b [2]byte
	for {
		if _, err := io.ReadFull(p.c, b[:]); err != nil {
			return
		}
		offerRumble(p.rumble, Rumble{Large: b[0], Small: b[1]})
	}
}

func encodeViiper(r Report) []byte {
	b := make([]byte, viiperReportLen)
	le := binary.LittleEndian
	le.PutUint32(b, uint32(r.Buttons))
	b[4], b[5] = r.LT, r.RT
	le.PutUint16(b[6:], uint16(r.LX))
	le.PutUint16(b[8:], uint16(r.LY))
	le.PutUint16(b[10:], uint16(r.RX))
	le.PutUint16(b[12:], uint16(r.RY))
	return b
}

func (p *viiperPad) Submit(r Report) error {
	_ = p.c.SetWriteDeadline(time.Now().Add(viiperWriteTimeout))
	_, err := p.c.Write(encodeViiper(r))
	return err
}

// Close düğmeleri bırakır ve kolu hemen kaldırır; yoksa sunucu onu 5 sn daha takılı tutar.
func (p *viiperPad) Close() error {
	var err error
	p.closeOnce.Do(func() {
		_ = p.c.SetWriteDeadline(time.Now().Add(200 * time.Millisecond))
		_, _ = p.c.Write(encodeViiper(Report{}))
		_ = p.c.Close()
		err = p.remove()
	})
	return err
}

func (p *viiperPad) remove() error {
	ctx, cancel := context.WithTimeout(context.Background(), viiperCloseTimeout)
	defer cancel()
	if p.dev != "" {
		if err := viiperCall(ctx, p.api, fmt.Sprintf("bus/%d/remove %s", p.bus, p.dev), nil); err != nil {
			return err
		}
	}
	return viiperCall(ctx, p.api, fmt.Sprintf("bus/remove %d", p.bus), nil)
}
