// Package identity, ajanın kalıcı kimliğini yönetir: cihaz ID'si, kendinden imzalı TLS
// sertifikası (özel anahtar DPAPI ile şifreli) ve yerel yönetim kanalı token'ı.
package identity

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"math/big"
	"os"
	"path/filepath"
	"time"

	"remotecontrol/windows-agent/internal/secdir"
)

// ErrCorruptIdentity: kimlik dosyalarından biri eksik veya bozuk. Kimlik sessizce yeniden
// üretilmez — üretilirse eşleşmiş kumandaların sabitlediği parmak izi geçersiz olur.
var ErrCorruptIdentity = errors.New("kimlik dosyaları eksik veya bozuk; sıfırlamak için device.json, cert.pem ve key.dpapi dosyalarını silin (eşleşmiş cihazlar yeniden eşleştirilmeli)")

const (
	deviceFile = "device.json"
	certFile   = "cert.pem"
	keyFile    = "key.dpapi"
	adminFile  = "admin.token"
)

// Identity, ajanın kalıcı kimliğidir.
type Identity struct {
	DeviceID    string
	DeviceName  string
	Cert        tls.Certificate
	Fingerprint [32]byte // SHA-256(DER sertifika)
}

// FingerprintHex, parmak izini 64 küçük harf hex olarak döner.
func (i *Identity) FingerprintHex() string { return hex.EncodeToString(i.Fingerprint[:]) }

type deviceJSON struct {
	DeviceID   string `json:"deviceId"`
	DeviceName string `json:"deviceName"`
}

// LoadOrCreate, dir içindeki kimliği yükler; hiçbir kimlik dosyası yoksa yenisini üretir.
func LoadOrCreate(dir string) (*Identity, error) {
	present := 0
	for _, f := range []string{deviceFile, certFile, keyFile} {
		if _, err := os.Stat(filepath.Join(dir, f)); err == nil {
			present++
		}
	}
	switch present {
	case 0:
		return create(dir)
	case 3:
		return load(dir)
	}
	return nil, ErrCorruptIdentity
}

func create(dir string) (*Identity, error) {
	id, err := newUUID()
	if err != nil {
		return nil, err
	}
	name, _ := os.Hostname()
	if name == "" {
		name = "Windows PC"
	}
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		return nil, err
	}
	serial, err := rand.Int(rand.Reader, new(big.Int).Lsh(big.NewInt(1), 128))
	if err != nil {
		return nil, err
	}
	now := time.Now().UTC()
	tmpl := &x509.Certificate{
		SerialNumber:          serial,
		Subject:               pkix.Name{CommonName: "rcontrol-" + id},
		NotBefore:             now.Add(-time.Hour),
		NotAfter:              now.AddDate(20, 0, 0),
		KeyUsage:              x509.KeyUsageDigitalSignature,
		ExtKeyUsage:           []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
		BasicConstraintsValid: true,
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	if err != nil {
		return nil, err
	}
	pkcs8, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		return nil, err
	}
	sealed, err := protect(pkcs8)
	if err != nil {
		return nil, fmt.Errorf("anahtar şifrelenemedi: %w", err)
	}
	dev, _ := json.MarshalIndent(deviceJSON{id, name}, "", "  ")
	certPEM := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})
	// Anahtar önce, device.json en son yazılır: yarıda kalırsa "eksik dosya" hatası alınır.
	for _, f := range []struct {
		name string
		data []byte
	}{{keyFile, sealed}, {certFile, certPEM}, {deviceFile, dev}} {
		if err := secdir.WriteFileAtomic(filepath.Join(dir, f.name), f.data, ""); err != nil {
			return nil, err
		}
	}
	return load(dir)
}

func load(dir string) (*Identity, error) {
	devRaw, err := os.ReadFile(filepath.Join(dir, deviceFile))
	if err != nil {
		return nil, err
	}
	var dev deviceJSON
	if err := json.Unmarshal(devRaw, &dev); err != nil || dev.DeviceID == "" {
		return nil, ErrCorruptIdentity
	}
	certPEM, err := os.ReadFile(filepath.Join(dir, certFile))
	if err != nil {
		return nil, err
	}
	sealed, err := os.ReadFile(filepath.Join(dir, keyFile))
	if err != nil {
		return nil, err
	}
	pkcs8, err := unprotect(sealed)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrCorruptIdentity, err)
	}
	keyPEM := pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: pkcs8})
	cert, err := tls.X509KeyPair(certPEM, keyPEM) // anahtar ile sertifikanın eşleştiğini de denetler
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrCorruptIdentity, err)
	}
	return &Identity{
		DeviceID:    dev.DeviceID,
		DeviceName:  dev.DeviceName,
		Cert:        cert,
		Fingerprint: sha256.Sum256(cert.Certificate[0]),
	}, nil
}

// LoadOrCreateAdminToken, yerel yönetim kanalının token'ını (32 bayt, base64url) döner;
// yoksa üretir. Dosya etkileşimli oturum kullanıcılarına okunabilir (ADR-0019).
func LoadOrCreateAdminToken(dir string) (string, error) {
	p := filepath.Join(dir, adminFile)
	if b, err := os.ReadFile(p); err == nil {
		if raw, err := base64.RawURLEncoding.DecodeString(string(b)); err == nil && len(raw) == 32 {
			return string(b), nil
		}
	}
	tok, err := RandomToken()
	if err != nil {
		return "", err
	}
	if err := secdir.WriteFileAtomic(p, []byte(tok), "(A;;FR;;;IU)"); err != nil {
		return "", err
	}
	return tok, nil
}

// RandomToken, 32 rastgele baytın dolgusuz base64url biçimidir (43 karakter).
func RandomToken() (string, error) {
	var b [32]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(b[:]), nil
}

func newUUID() (string, error) {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	b[6] = b[6]&0x0f | 0x40
	b[8] = b[8]&0x3f | 0x80
	h := hex.EncodeToString(b[:])
	return h[0:8] + "-" + h[8:12] + "-" + h[12:16] + "-" + h[16:20] + "-" + h[20:], nil
}
