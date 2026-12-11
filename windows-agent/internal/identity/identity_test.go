package identity

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/x509"
	"encoding/base64"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/sys/windows"
)

func TestLoadOrCreateStable(t *testing.T) {
	dir := t.TempDir()
	a, err := LoadOrCreate(dir)
	if err != nil {
		t.Fatal(err)
	}
	b, err := LoadOrCreate(dir)
	if err != nil {
		t.Fatal(err)
	}
	if a.DeviceID != b.DeviceID || a.Fingerprint != b.Fingerprint {
		t.Fatalf("ikinci yükleme farklı kimlik verdi: %s/%x vs %s/%x", a.DeviceID, a.Fingerprint, b.DeviceID, b.Fingerprint)
	}
	if len(a.DeviceID) != 36 || a.DeviceID[14] != '4' {
		t.Fatalf("DeviceID UUID v4 değil: %q", a.DeviceID)
	}
	if a.DeviceName == "" {
		t.Fatal("DeviceName boş")
	}
	if got := a.FingerprintHex(); len(got) != 64 || strings.ToLower(got) != got {
		t.Fatalf("FingerprintHex = %q", got)
	}
	cert, err := x509.ParseCertificate(a.Cert.Certificate[0])
	if err != nil {
		t.Fatal(err)
	}
	if cert.Subject.CommonName != "rcontrol-"+a.DeviceID {
		t.Fatalf("CN = %q", cert.Subject.CommonName)
	}
	pub, ok := cert.PublicKey.(*ecdsa.PublicKey)
	if !ok || pub.Curve != elliptic.P256() {
		t.Fatalf("anahtar P-256 ECDSA değil: %T", cert.PublicKey)
	}
	if years := cert.NotAfter.Sub(cert.NotBefore).Hours() / 24 / 365; years < 19.9 {
		t.Fatalf("geçerlilik %.1f yıl, 20 bekleniyor", years)
	}
	key, _ := os.ReadFile(filepath.Join(dir, "key.dpapi"))
	if strings.Contains(string(key), "PRIVATE KEY") || len(key) == 0 {
		t.Fatal("özel anahtar düz metin saklanmamalı")
	}
}

func TestCorruptKeyIsError(t *testing.T) {
	dir := t.TempDir()
	if _, err := LoadOrCreate(dir); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "key.dpapi"), []byte("bozuk"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := LoadOrCreate(dir); !errors.Is(err, ErrCorruptIdentity) {
		t.Fatalf("err = %v, want ErrCorruptIdentity", err)
	}
}

func TestMissingCertIsError(t *testing.T) {
	dir := t.TempDir()
	if _, err := LoadOrCreate(dir); err != nil {
		t.Fatal(err)
	}
	os.Remove(filepath.Join(dir, "cert.pem"))
	if _, err := LoadOrCreate(dir); !errors.Is(err, ErrCorruptIdentity) {
		t.Fatalf("err = %v, want ErrCorruptIdentity (sessizce yeniden üretmemeli)", err)
	}
}

func TestAdminTokenFormatAndACL(t *testing.T) {
	dir := t.TempDir()
	tok, err := LoadOrCreateAdminToken(dir)
	if err != nil {
		t.Fatal(err)
	}
	if b, err := base64.RawURLEncoding.DecodeString(tok); err != nil || len(b) != 32 || len(tok) != 43 {
		t.Fatalf("token biçimi: %q (%v)", tok, err)
	}
	again, err := LoadOrCreateAdminToken(dir)
	if err != nil || again != tok {
		t.Fatalf("ikinci çağrı aynı token'ı dönmeli: %q %v", again, err)
	}
	sd, err := windows.GetNamedSecurityInfo(filepath.Join(dir, "admin.token"), windows.SE_FILE_OBJECT, windows.DACL_SECURITY_INFORMATION)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(sd.String(), "(A;;FR;;;IU)") {
		t.Fatalf("DACL INTERACTIVE okuma içermeli: %s", sd)
	}
}
