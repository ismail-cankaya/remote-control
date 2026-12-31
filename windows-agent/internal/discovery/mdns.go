// Package discovery, ajanı yerel ağda mDNS/DNS-SD ile `_rcontrol._tcp` olarak duyurur.
package discovery

import (
	"context"
	"errors"
	"slices"
	"strconv"
	"time"
	"unicode/utf8"

	"github.com/libp2p/zeroconf/v2"

	"remotecontrol/windows-agent/internal/protocol"
)

// ServiceType, DNS-SD hizmet türüdür.
const ServiceType = "_rcontrol._tcp"

// Info, TXT kaydına yazılan ajan bilgisidir.
type Info struct {
	DeviceID, Name, Fingerprint string
}

// TXT, kayıt dizelerini üretir: v, id, name, platform, fp. Her dize ≤ 255 bayt;
// uzun ad UTF-8 karakter sınırında kırpılır.
func TXT(i Info) []string {
	return []string{
		"v=" + strconv.Itoa(protocol.Version),
		"id=" + i.DeviceID,
		clipTo("name="+i.Name, 255),
		"platform=windows",
		"fp=" + i.Fingerprint,
	}
}

// Announce, ctx bitene kadar duyurur. Örnek adı cihaz adıdır.
func Announce(ctx context.Context, i Info, port int) error {
	instance := clipTo(i.Name, 63) // DNS etiket sınırı
	srv, err := zeroconf.Register(instance, ServiceType, "local.", port, TXT(i), nil)
	if err != nil {
		return err
	}
	<-ctx.Done()
	srv.Shutdown()
	return nil
}

// clipTo, s'yi UTF-8 karakter sınırında en fazla n bayta kırpar.
func clipTo(s string, n int) string {
	for len(s) > n {
		_, size := utf8.DecodeLastRuneInString(s)
		s = s[:len(s)-size]
	}
	return s
}

// ErrNotFound: cihaz yerel ağda görünmüyor.
var ErrNotFound = errors.New("discovery: cihaz bulunamadı")

// findTime, aramanın en uzun süresidir.
const findTime = 4 * time.Second

// Find, kimliği id olan ajanın yerel ağdaki adresidir. TXT kaydı imzasızdır: çağıran sertifikayı
// ayrıca denetler.
func Find(ctx context.Context, id string) (host string, port int, err error) {
	ctx, cancel := context.WithTimeout(ctx, findTime)
	defer cancel()
	found := make(chan *zeroconf.ServiceEntry, 16)
	fail := make(chan error, 1)
	go func() { fail <- zeroconf.Browse(ctx, ServiceType, "local.", found) }()
	for {
		select {
		case e, ok := <-found:
			if !ok {
				return "", 0, ErrNotFound
			}
			if h, ok := match(e, id); ok {
				return h, e.Port, nil
			}
		case err := <-fail:
			if err == nil || ctx.Err() != nil {
				err = ErrNotFound
			}
			return "", 0, err
		}
	}
}

func match(e *zeroconf.ServiceEntry, id string) (string, bool) {
	if e == nil || len(e.AddrIPv4) == 0 || !slices.Contains(e.Text, "id="+id) {
		return "", false
	}
	return e.AddrIPv4[0].String(), true
}
