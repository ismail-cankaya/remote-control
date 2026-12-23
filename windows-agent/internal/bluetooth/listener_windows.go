// Package bluetooth, ajanın Bluetooth (RFCOMM) dinleyicisidir (ADR-0042). Yalnız bayt taşır:
// TLS, parmak izi ve eşleşme denetimi üstteki sunucudadır.
package bluetooth

import (
	"errors"
	"fmt"
	"net"
	"os"
	"sync"
	"unsafe"

	"golang.org/x/sys/windows"
)

// ServiceUUID, ajanın Bluetooth hizmet kimliğidir (protocol/README.md).
var ServiceUUID = windows.GUID{Data1: 0xda425e63, Data2: 0x2f63, Data3: 0x460e, Data4: [8]byte{0x96, 0x5d, 0x70, 0x00, 0xee, 0xe4, 0xbd, 0x2f}}

const (
	afBTH           = 32
	protoRFCOMM     = 3
	solRFCOMM       = 3
	soAuthenticate  = 0x80000001
	soEncrypt       = 2
	portAny         = 0xFFFFFFFF
	nsBTH           = 16
	serviceRegister = 0
	serviceDelete   = 2
	sdBoth          = 2
)

var (
	ws2           = windows.NewLazySystemDLL("ws2_32.dll")
	procAccept    = ws2.NewProc("accept")
	procBind      = ws2.NewProc("bind")
	procName      = ws2.NewProc("getsockname")
	procOpt       = ws2.NewProc("setsockopt")
	procSend      = ws2.NewProc("send")
	procRecv      = ws2.NewProc("recv")
	procSetSvc    = ws2.NewProc("WSASetServiceW")
	startupOnce   sync.Once
	errStartup    error
	invalidSocket = ^uintptr(0)
)

// sockaddr, SOCKADDR_BTH'dir: 30 bayt, hizalamasız.
type sockaddr [30]byte

func newSockaddr(port uint32) (a sockaddr) {
	a[0] = afBTH
	*(*[4]byte)(a[26:]) = *(*[4]byte)(unsafe.Pointer(&port))
	return a
}

func (a *sockaddr) addr() Addr {
	var v uint64
	for i := 7; i >= 0; i-- {
		v = v<<8 | uint64(a[2+i])
	}
	return Addr(v)
}

// Addr, Bluetooth aygıt adresidir.
type Addr uint64

func (Addr) Network() string { return "bluetooth" }
func (a Addr) String() string {
	return fmt.Sprintf("%02X:%02X:%02X:%02X:%02X:%02X", byte(a>>40), byte(a>>32), byte(a>>24), byte(a>>16), byte(a>>8), byte(a))
}

func call(p *windows.LazyProc, args ...uintptr) error {
	if r, _, err := p.Call(args...); int32(r) == -1 {
		return err
	}
	return nil
}

// Listener, RFCOMM net.Listener'ıdır.
type Listener struct {
	fd    windows.Handle
	local sockaddr
	once  sync.Once
}

// Listen, kimliği doğrulanmış ve şifreli RFCOMM hizmeti açar ve duyurur. Radyo yoksa ya da
// kapalıysa hata döner; çağıran sonra yeniden dener.
func Listen(name string) (*Listener, error) {
	startupOnce.Do(func() {
		var d windows.WSAData
		errStartup = windows.WSAStartup(0x202, &d)
	})
	if errStartup != nil {
		return nil, errStartup
	}
	fd, err := windows.Socket(afBTH, windows.SOCK_STREAM, protoRFCOMM)
	if err != nil {
		return nil, fmt.Errorf("bluetooth soketi: %w", err)
	}
	l := &Listener{fd: fd, local: newSockaddr(portAny)}
	one := uint32(1)
	size := int32(len(l.local))
	for _, step := range []struct {
		name string
		run  func() error
	}{
		{"kimlik doğrulama", func() error {
			return call(procOpt, uintptr(fd), solRFCOMM, soAuthenticate, uintptr(unsafe.Pointer(&one)), 4)
		}},
		{"şifreleme", func() error {
			return call(procOpt, uintptr(fd), solRFCOMM, soEncrypt, uintptr(unsafe.Pointer(&one)), 4)
		}},
		{"bağlama", func() error {
			return call(procBind, uintptr(fd), uintptr(unsafe.Pointer(&l.local)), uintptr(len(l.local)))
		}},
		{"adres", func() error {
			return call(procName, uintptr(fd), uintptr(unsafe.Pointer(&l.local)), uintptr(unsafe.Pointer(&size)))
		}},
		{"dinleme", func() error { return windows.Listen(fd, 4) }},
		{"duyuru", func() error { return l.announce(name, serviceRegister) }},
	} {
		if err := step.run(); err != nil {
			_ = windows.Closesocket(fd)
			return nil, fmt.Errorf("bluetooth %s: %w", step.name, err)
		}
	}
	return l, nil
}

type socketAddress struct {
	ptr *sockaddr
	n   int32
}

type csaddrInfo struct {
	local, remote   socketAddress
	socktype, proto int32
}

type querySet struct {
	size         uint32
	name         *uint16
	class        *windows.GUID
	version      uintptr
	comment      *uint16
	namespace    uint32
	provider     uintptr
	context      *uint16
	protocols    uint32
	protocolList uintptr
	query        *uint16
	addrs        uint32
	addrList     *csaddrInfo
	outputFlags  uint32
	blob         uintptr
}

func (l *Listener) announce(name string, op uintptr) error {
	n, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return err
	}
	a := socketAddress{&l.local, int32(len(l.local))}
	info := csaddrInfo{local: a, remote: a, socktype: windows.SOCK_STREAM, proto: protoRFCOMM}
	class := ServiceUUID
	q := querySet{name: n, class: &class, namespace: nsBTH, addrs: 1, addrList: &info}
	q.size = uint32(unsafe.Sizeof(q))
	return call(procSetSvc, uintptr(unsafe.Pointer(&q)), op, 0)
}

func (l *Listener) Accept() (net.Conn, error) {
	var peer sockaddr
	size := int32(len(peer))
	fd, _, err := procAccept.Call(uintptr(l.fd), uintptr(unsafe.Pointer(&peer)), uintptr(unsafe.Pointer(&size)))
	if fd == invalidSocket {
		if errors.Is(err, windows.WSAENOTSOCK) || errors.Is(err, windows.WSAEINTR) {
			return nil, net.ErrClosed
		}
		return nil, os.NewSyscallError("accept", err)
	}
	return newConn(&stream{fd: windows.Handle(fd)}, l.local.addr(), peer.addr()), nil
}

func (l *Listener) Addr() net.Addr { return l.local.addr() }

func (l *Listener) Close() error {
	var err error
	l.once.Do(func() {
		_ = l.announce("", serviceDelete)
		err = windows.Closesocket(l.fd)
	})
	return err
}

// stream, engelleyen soket akışıdır.
type stream struct {
	fd   windows.Handle
	once sync.Once
}

func (s *stream) Read(b []byte) (int, error) {
	r, _, err := procRecv.Call(uintptr(s.fd), uintptr(unsafe.Pointer(&b[0])), uintptr(len(b)), 0)
	if int32(r) < 0 {
		return 0, err
	}
	return int(r), nil
}

func (s *stream) Write(b []byte) (int, error) {
	n := 0
	for n < len(b) {
		r, _, err := procSend.Call(uintptr(s.fd), uintptr(unsafe.Pointer(&b[n])), uintptr(len(b)-n), 0)
		if int32(r) < 0 {
			return n, err
		}
		n += int(r)
	}
	return n, nil
}

func (s *stream) Close() error {
	s.once.Do(func() {
		_ = windows.Shutdown(s.fd, sdBoth)
		_ = windows.Closesocket(s.fd)
	})
	return nil
}
