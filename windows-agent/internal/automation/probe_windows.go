package automation

import (
	"errors"
	"fmt"
	"net"
	"net/netip"
	"unsafe"

	"golang.org/x/sys/windows"
)

var procResolve = windows.NewLazySystemDLL("iphlpapi.dll").NewProc("ResolveIpNetEntry2")

// ipnetRow2, MIB_IPNET_ROW2'dir (88 bayt).
type ipnetRow2 struct {
	Family    uint16
	Port      uint16
	Addr      [4]byte
	_         [20]byte // SOCKADDR_INET'in kalanı
	IfIndex   uint32
	IfLuid    uint64
	Phys      [32]byte
	PhysLen   uint32
	State     uint32
	Flags     uint32
	Reachable uint32
}

var errNotLocal = errors.New("adres bu bilgisayarın ağında değil")

// ProbeARP, yerel ağdaki adresin MAC'ini önbelleğe bakmadan sorar. Telefonda uygulama açık
// olmasa da çalışır. Adres ağda değilse errNotLocal.
func ProbeARP(ip netip.Addr) (string, error) {
	idx, err := interfaceFor(ip)
	if err != nil {
		return "", err
	}
	row := ipnetRow2{Family: windows.AF_INET, Addr: ip.As4(), IfIndex: idx}
	r, _, _ := procResolve.Call(uintptr(unsafe.Pointer(&row)), 0)
	switch e := windows.Errno(r); e {
	case 0:
		if row.PhysLen == 0 || row.PhysLen > 32 {
			return "", ErrNoAnswer
		}
		return net.HardwareAddr(row.Phys[:row.PhysLen]).String(), nil
	case windows.ERROR_BAD_NET_NAME, windows.ERROR_NOT_FOUND, windows.ERROR_HOST_UNREACHABLE, windows.ERROR_GEN_FAILURE, windows.WAIT_TIMEOUT, windows.ERROR_TIMEOUT:
		return "", ErrNoAnswer
	default:
		return "", fmt.Errorf("ResolveIpNetEntry2: %w", e)
	}
}

// interfaceFor, ip'yi içeren ağa bağlı ve açık arayüzdür.
func interfaceFor(ip netip.Addr) (uint32, error) {
	ifs, err := net.Interfaces()
	if err != nil {
		return 0, err
	}
	for _, i := range ifs {
		if i.Flags&net.FlagUp == 0 || i.Flags&net.FlagRunning == 0 || len(i.HardwareAddr) == 0 {
			continue
		}
		addrs, err := i.Addrs()
		if err != nil {
			continue
		}
		for _, a := range addrs {
			n, ok := a.(*net.IPNet)
			if ok && n.Contains(ip.AsSlice()) && !n.IP.Equal(ip.AsSlice()) {
				return uint32(i.Index), nil
			}
		}
	}
	return 0, errNotLocal
}
