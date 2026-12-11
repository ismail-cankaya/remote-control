package netutil

import (
	"net"
	"testing"
)

func TestPrimaryIPv4NotLoopback(t *testing.T) {
	s, err := PrimaryIPv4()
	if err != nil {
		t.Skipf("ağ bağlantısı yok: %v", err)
	}
	ip := net.ParseIP(s)
	if ip == nil || ip.To4() == nil || ip.IsLoopback() || ip.IsLinkLocalUnicast() {
		t.Fatalf("PrimaryIPv4 = %q", s)
	}
}

func TestUsable(t *testing.T) {
	for in, want := range map[string]bool{"192.168.1.5": true, "100.64.1.2": true, "127.0.0.1": false, "169.254.3.4": false, "::1": false} {
		if got := usable(net.ParseIP(in)); got != want {
			t.Errorf("usable(%s) = %v", in, got)
		}
	}
}
