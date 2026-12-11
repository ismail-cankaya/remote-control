// Package netutil, ağ yardımcılarıdır.
package netutil

import (
	"errors"
	"net"
)

// PrimaryIPv4, varsayılan rotanın yerel IPv4 adresini döner (QR'a yazılır). UDP "bağlantısı"
// yalnız rota seçtirir, paket gönderilmez. Loopback/link-local ise hata.
func PrimaryIPv4() (string, error) {
	c, err := net.Dial("udp4", "192.0.2.1:9") // TEST-NET-1, ulaşılmaz adres
	if err != nil {
		return "", err
	}
	defer c.Close()
	ip := c.LocalAddr().(*net.UDPAddr).IP
	if !usable(ip) {
		return "", errors.New("kullanılabilir IPv4 adresi yok")
	}
	return ip.String(), nil
}

func usable(ip net.IP) bool {
	return ip != nil && ip.To4() != nil && !ip.IsLoopback() && !ip.IsLinkLocalUnicast() && !ip.IsUnspecified()
}
