package store

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

var t0 = time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)

func TestPairedStoreRoundTrip(t *testing.T) {
	p := filepath.Join(t.TempDir(), "paired.json")
	s, err := Open(p)
	if err != nil {
		t.Fatal(err)
	}
	d := Device{ClientID: "c1", Name: "Çağrı'nın Telefonu", Platform: "android", PairedAt: t0, LastSeenAt: t0}
	if err := s.Add(d, "gizli-token-1"); err != nil {
		t.Fatal(err)
	}
	s2, err := Open(p)
	if err != nil {
		t.Fatal(err)
	}
	got, ok := s2.FindByToken("gizli-token-1")
	if !ok || got.Name != "Çağrı'nın Telefonu" || got.Platform != "android" || !got.PairedAt.Equal(t0) {
		t.Fatalf("FindByToken = %+v, %v", got, ok)
	}
	if _, ok := s2.FindByToken("yanlis"); ok {
		t.Fatal("yanlış token bulunmamalı")
	}
	if list := s2.List(); len(list) != 1 {
		t.Fatalf("List = %v", list)
	}
}

func TestFindByTokenAfterReplace(t *testing.T) {
	s, _ := Open(filepath.Join(t.TempDir(), "paired.json"))
	s.Add(Device{ClientID: "c1", Name: "A"}, "eski")
	s.Add(Device{ClientID: "c1", Name: "A2"}, "yeni")
	if _, ok := s.FindByToken("eski"); ok {
		t.Fatal("aynı clientId yeniden eşleşince eski token geçersiz olmalı")
	}
	if d, ok := s.FindByToken("yeni"); !ok || d.Name != "A2" {
		t.Fatalf("yeni token: %+v %v", d, ok)
	}
	if n := len(s.List()); n != 1 {
		t.Fatalf("kayıt sayısı = %d, want 1", n)
	}
}

func TestStoreKeepsOnlyHash(t *testing.T) {
	p := filepath.Join(t.TempDir(), "paired.json")
	s, _ := Open(p)
	s.Add(Device{ClientID: "c1"}, "duz-metin-token")
	b, _ := os.ReadFile(p)
	if strings.Contains(string(b), "duz-metin-token") {
		t.Fatalf("dosyada düz token var: %s", b)
	}
}

func TestRemoveAndTouch(t *testing.T) {
	p := filepath.Join(t.TempDir(), "paired.json")
	s, _ := Open(p)
	s.Add(Device{ClientID: "c1"}, "t1")
	later := t0.Add(time.Hour)
	if err := s.Touch("c1", later); err != nil {
		t.Fatal(err)
	}
	if d, _ := s.FindByToken("t1"); !d.LastSeenAt.Equal(later) {
		t.Fatalf("LastSeenAt = %v", d.LastSeenAt)
	}
	if ok, err := s.Remove("c1"); !ok || err != nil {
		t.Fatalf("Remove = %v %v", ok, err)
	}
	if ok, _ := s.Remove("c1"); ok {
		t.Fatal("ikinci Remove false olmalı")
	}
	s2, _ := Open(p)
	if _, ok := s2.FindByToken("t1"); ok {
		t.Fatal("silinen cihaz diskten de silinmeli")
	}
}

func TestCorruptFileIsError(t *testing.T) {
	p := filepath.Join(t.TempDir(), "paired.json")
	os.WriteFile(p, []byte("{bozuk"), 0o600)
	if _, err := Open(p); err == nil {
		t.Fatal("bozuk dosya hata vermeli (sessizce boş liste değil)")
	}
}
