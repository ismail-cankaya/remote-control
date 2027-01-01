//go:build spike

package helper

import (
	"testing"
	"time"
)

// Gerçek gösterge penceresini 2 sn açar, metni günceller ve kapatır.
func TestSpikeIndicator(t *testing.T) {
	o := &WindowsOps{}
	if err := o.ScreenIndicator(true, false, "Test Telefonu"); err != nil {
		t.Fatal(err)
	}
	ind.mu.Lock()
	hwnd := ind.hwnd
	ind.mu.Unlock()
	if hwnd == 0 {
		t.Fatal("pencere yok")
	}
	time.Sleep(time.Second)
	if err := o.ScreenIndicator(true, false, "Başka"); err != nil {
		t.Fatal(err)
	}
	time.Sleep(time.Second)
	_ = o.ScreenIndicator(false, false, "")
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

// Gerçek soru kutusu: 1,5 sn'de kendiliğinden kapanır (yanıt verilmezse timedOut).
func TestSpikeConfirmTimesOut(t *testing.T) {
	ok, timedOut, err := (&WindowsOps{}).ConfirmElevation("Test Telefonu", 1500*time.Millisecond)
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("approved=%v timedOut=%v", ok, timedOut)
	if !timedOut && !ok {
		t.Log("kullanıcı Hayır'a bastı")
	}
}

// Gerçek görüşme göstergesi: şerit ve Bitir düğmesi açılır, tıklama algılanır, kapatılan
// pencere fark edilir, kapatıp hemen açmak çalışır.
func TestSpikeCallIndicator(t *testing.T) {
	s := &WindowsSupport{}
	open := func() {
		t.Helper()
		if err := s.CallIndicator(true, "Test Telefonu", []string{"pcMic"}, nil, 0); err != nil {
			t.Fatal(err)
		}
		if !s.CallIndicatorShown() || s.CallEndPressed() {
			t.Fatal("gösterge ekranda değil")
		}
	}
	open()
	o := &WindowsOps{}
	_ = o.ScreenIndicator(true, false, "Test Telefonu")
	_ = o.ScreenIndicator(false, false, "")
	if !s.CallIndicatorShown() {
		t.Fatal("ekran göstergesinin kapanması görüşmeyi etkilememeli")
	}
	time.Sleep(500 * time.Millisecond)
	ind.mu.Lock()
	end := ind.end
	ind.mu.Unlock()
	sendIndicator(end, wmLButtonUp)
	if !s.CallEndPressed() {
		t.Fatal("Bitir algılanmadı")
	}
	for range 20 {
		_ = s.CallIndicator(false, "", nil, nil, 0)
		if s.CallIndicatorShown() {
			t.Fatal("kapanmadı")
		}
		open()
	}
	sendIndicator(ind.strip(), wmClose) // pencereyi başkası kapattı
	if s.CallIndicatorShown() {
		t.Fatal("kapanan gösterge fark edilmedi")
	}
	open()
	_ = s.CallIndicator(false, "", nil, nil, 0)
}
