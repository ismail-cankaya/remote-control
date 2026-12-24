//go:build windows

package balance

import (
	"testing"
	"time"

	"golang.org/x/sys/windows"
)

// Yalnız okuma: saatler, dilimler ve hesaplar. Oturum ayırma çağrılmaz.
func TestSystemReads(t *testing.T) {
	if up, awake := Uptime(), Awake(); up <= 0 || awake <= 0 || awake > up+time.Minute {
		t.Errorf("saatler: %v %v", up, awake)
	}
	if z := Zone(); z == "" {
		t.Error("dilim adı boş")
	} else if off, ok := Offset(z, time.Now()); !ok {
		t.Errorf("%s bulunamadı", z)
	} else if _, want := time.Now().Zone(); off != want {
		t.Errorf("%s farkı %d, beklenen %d", z, off, want)
	}
	summer, winter := time.Date(2027, 7, 1, 12, 0, 0, 0, time.UTC), time.Date(2027, 1, 1, 12, 0, 0, 0, time.UTC)
	for _, c := range []struct {
		zone string
		at   time.Time
		want int
	}{
		{"Turkey Standard Time", summer, 3 * 3600}, {"Turkey Standard Time", winter, 3 * 3600},
		{"W. Europe Standard Time", summer, 2 * 3600}, {"W. Europe Standard Time", winter, 3600},
	} {
		if got, ok := Offset(c.zone, c.at); !ok || got != c.want {
			t.Errorf("%s %v: %d %v", c.zone, c.at, got, ok)
		}
	}
	if _, ok := Offset("Yok", time.Now()); ok {
		t.Error("olmayan dilim bulundu")
	}

	u, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		t.Fatal(err)
	}
	me := u.User.Sid.String()
	list, err := Accounts()
	if err != nil {
		t.Fatal(err)
	}
	found, admin := false, false
	for _, a := range list {
		if a.SID == "" || a.Name == "" {
			t.Error("eksik hesap")
		}
		found, admin = found || a.SID == me, admin || a.Admin
	}
	if !found || !admin {
		t.Errorf("kendi hesabı %v, yönetici %v (%d hesap)", found, admin, len(list))
	}
	if sid, err := SIDOf(accountName(u.User.Sid)); err != nil || sid != me {
		t.Errorf("SIDOf: %v", err)
	}
}
