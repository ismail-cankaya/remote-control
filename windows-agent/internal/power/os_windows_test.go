//go:build windows

package power

import (
	"testing"
	"time"
)

// InitiateShutdownW, gecikme > 0 iken SHUTDOWN_FORCE_SELF ister ve oturum açık
// başka kullanıcı varken FORCE_OTHERS olmadan reddeder; servis (SYSTEM) için
// gecikmeli/zorlamasız istek çalışmaz. InitiateSystemShutdownExW kullanılır.
func TestWindowsShutdownUsesInitiateSystemShutdownEx(t *testing.T) {
	if got := procInitiate.Name; got != "InitiateSystemShutdownExW" {
		t.Fatalf("kapatma çağrısı = %s", got)
	}
}

func TestSystemShutdownArgs(t *testing.T) {
	cases := []struct {
		restart, force bool
		delay          time.Duration
		timeout        uint32
		forceApps      uintptr
		reboot         uintptr
	}{
		{false, false, 30 * time.Second, 30, 0, 0},
		{true, false, 0, 0, 0, 1},
		{true, true, 300 * time.Second, 300, 1, 1},
		{false, true, 0, 0, 1, 0},
	}
	for _, c := range cases {
		timeout, forceApps, reboot := systemShutdownArgs(c.restart, c.delay, c.force)
		if timeout != c.timeout || forceApps != c.forceApps || reboot != c.reboot {
			t.Errorf("args(%v,%v,%v) = %d,%d,%d", c.restart, c.delay, c.force, timeout, forceApps, reboot)
		}
	}
}
