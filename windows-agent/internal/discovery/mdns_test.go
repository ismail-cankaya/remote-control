package discovery

import (
	"strings"
	"testing"
	"unicode/utf8"
)

func TestTXTRecord(t *testing.T) {
	got := TXT(Info{DeviceID: "id-1", Name: "Çalışma Masası PC", Fingerprint: strings.Repeat("ab", 32)})
	want := []string{"v=1", "id=id-1", "name=Çalışma Masası PC", "platform=windows", "fp=" + strings.Repeat("ab", 32)}
	if strings.Join(got, "|") != strings.Join(want, "|") {
		t.Fatalf("TXT = %q", got)
	}
}

func TestTXTLongTurkishNameTruncatedOnRuneBoundary(t *testing.T) {
	name := strings.Repeat("ğ", 200) // 400 bayt
	for _, s := range TXT(Info{DeviceID: "x", Name: name, Fingerprint: "f"}) {
		if len(s) > 255 {
			t.Fatalf("TXT dizesi %d bayt (≤255)", len(s))
		}
		if !utf8.ValidString(s) {
			t.Fatalf("UTF-8 karakter ortasından kesildi: %q", s)
		}
		if strings.HasPrefix(s, "name=") && len(s) < 250 {
			t.Fatalf("ad gereğinden çok kısaldı: %d bayt", len(s))
		}
	}
}
