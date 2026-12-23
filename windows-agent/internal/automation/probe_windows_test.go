package automation

import (
	"errors"
	"net/netip"
	"os"
	"testing"
	"unsafe"
)

func TestSatırBoyutu(t *testing.T) {
	if n := unsafe.Sizeof(ipnetRow2{}); n != 88 {
		t.Fatalf("MIB_IPNET_ROW2 = %d bayt", n)
	}
}

func TestUzakAdresBilinmez(t *testing.T) {
	if _, err := ProbeARP(netip.MustParseAddr("192.0.2.1")); err == nil || errors.Is(err, ErrNoAnswer) {
		t.Fatalf("uzak adres: %v", err)
	}
}

// RC_ARP_IP=<adres>: yerel ağda elle deneme.
func TestARPCanli(t *testing.T) {
	s := os.Getenv("RC_ARP_IP")
	if s == "" {
		t.Skip("RC_ARP_IP yok")
	}
	mac, err := ProbeARP(netip.MustParseAddr(s))
	t.Logf("mac uzunluğu=%d err=%v", len(mac), err)
}
