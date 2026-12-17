//go:build spike

package helper

import (
	"testing"
	"time"
)

// Gerçek gösterge penceresini 2 sn açar, metni günceller ve kapatır.
func TestSpikeIndicator(t *testing.T) {
	o := &WindowsOps{}
	if err := o.ScreenIndicator(true, "Test Telefonu"); err != nil {
		t.Fatal(err)
	}
	ind.mu.Lock()
	hwnd := ind.hwnd
	ind.mu.Unlock()
	if hwnd == 0 {
		t.Fatal("pencere yok")
	}
	time.Sleep(time.Second)
	if err := o.ScreenIndicator(true, "Başka"); err != nil {
		t.Fatal(err)
	}
	time.Sleep(time.Second)
	_ = o.ScreenIndicator(false, "")
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		ind.mu.Lock()
		h := ind.hwnd
		ind.mu.Unlock()
		if h == 0 {
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatal("pencere kapanmadı")
}
