package driversetup

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

var updateKey, _ = rsa.GenerateKey(rand.Reader, 2048)

func spki(k *rsa.PrivateKey) string {
	der, _ := x509.MarshalPKIXPublicKey(&k.PublicKey)
	return base64.StdEncoding.EncodeToString(der)
}

func signed(k *rsa.PrivateKey, manifest string) string {
	sum := sha256.Sum256([]byte(manifest))
	sig, _ := rsa.SignPKCS1v15(nil, k, crypto.SHA256, sum[:])
	b, _ := json.Marshal(map[string]string{"manifest": manifest, "signature": base64.StdEncoding.EncodeToString(sig)})
	return string(b)
}

const setupBody = "kurulum paketi"

func manifestFor(version string) string {
	return `{"app":"remote-control","version":"` + version + `","windows":{"size":14,"sha256":"` + hash(setupBody) + `"},"notes":{"tr":"Yenilik"}}`
}

type updateEnv struct {
	*Updater
	exe    string
	os     *fakeOS
	json   string // sunucudaki bildirim; boşsa 404
	starts [][]string
	err    error
}

func newUpdateEnv(t *testing.T) *updateEnv {
	e := &updateEnv{exe: t.TempDir(), os: &fakeOS{}, json: signed(updateKey, manifestFor("6.1.0"))}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch {
		case r.URL.Path == "/latest/download/update.json" && e.json != "":
			w.Write([]byte(e.json))
		case r.URL.Path == "/download/v6.1.0/RemoteControl-Setup-6.1.0.exe":
			w.Write([]byte(setupBody))
		default:
			http.NotFound(w, r)
		}
	}))
	t.Cleanup(srv.Close)
	e.Updater = NewUpdater(e.exe, e.os, "6.0.0", func(path string, args ...string) error {
		b, err := os.ReadFile(path)
		if err != nil || string(b) != setupBody {
			t.Errorf("denetlenmemiş paket: %q %v", b, err)
		}
		if p := ReadUpdate(e.exe); p.Step != StepInstall || p.Target != "6.1.0" || p.Session != 3 {
			t.Errorf("başlatırken durum = %+v", p)
		}
		e.starts = append(e.starts, append([]string{filepath.Base(path)}, args...))
		return e.err
	})
	e.Client, e.Base, e.Key = srv.Client(), srv.URL+"/", spki(updateKey)
	return e
}

func TestGüncellemeKurulur(t *testing.T) {
	e := newUpdateEnv(t)
	if s := e.CheckStatus(context.Background()); s.Latest != "6.1.0" || s.Notes["tr"] != "Yenilik" || s.Reason != "" {
		t.Fatalf("durum = %+v", s)
	}
	if err := e.Install(context.Background(), 3); err != nil || !e.os.released {
		t.Fatal(err)
	}
	if len(e.starts) != 1 || e.starts[0][0] != "RemoteControl-Setup-6.1.0.exe" || !slices.Contains(e.starts[0], "/RCUPDATE=1") {
		t.Fatalf("başlatılan = %v", e.starts)
	}
	p := ReadUpdate(e.exe)
	now := time.Unix(p.Started, 0).Add(time.Minute)
	if !p.Reopen(3, now) || p.Reopen(2, now) || p.Reopen(3, now.Add(time.Hour)) || p.Reopen(3, now.Add(-time.Hour)) {
		t.Error("yeniden açma koşulu")
	}
	FinishUpdate(e.exe, "6.1.0")
	if p := ReadUpdate(e.exe); p.Step != StepDone || p.Reopen(3, now) {
		t.Errorf("sonuç = %+v", p)
	}
	if left, _ := filepath.Glob(filepath.Join(e.Dir, "*.exe")); len(left) != 0 {
		t.Errorf("paket kaldı: %v", left)
	}
}

func TestGüncellemeYarımKalırsaYazılır(t *testing.T) {
	e := newUpdateEnv(t)
	if err := e.Install(context.Background(), 3); err != nil {
		t.Fatal(err)
	}
	FinishUpdate(e.exe, "6.0.0") // paket hata verdi, eski servis geri kuruldu
	if p := ReadUpdate(e.exe); p.Step != StepFailed || p.Reason != ReasonInstaller || p.Target != "6.1.0" {
		t.Errorf("sonuç = %+v", p)
	}
}

func TestGüncellemeHataları(t *testing.T) {
	other, _ := rsa.GenerateKey(rand.Reader, 2048)
	small, _ := rsa.GenerateKey(rand.Reader, 1024)
	for name, tc := range map[string]struct {
		change func(e *updateEnv)
		want   string
	}{
		"yayım yok":      {func(e *updateEnv) { e.json = "" }, ReasonMissing},
		"aynı sürüm":     {func(e *updateEnv) { e.Current = "6.1.0" }, ReasonMissing},
		"eski sürüm":     {func(e *updateEnv) { e.Current = "6.10.0" }, ReasonMissing},
		"windows yok":    {func(e *updateEnv) { e.json = signed(updateKey, `{"app":"remote-control","version":"6.1.0"}`) }, ReasonMissing},
		"başka anahtar":  {func(e *updateEnv) { e.json = signed(other, manifestFor("6.1.0")) }, ReasonSignature},
		"değişmiş":       {func(e *updateEnv) { e.json = strings.Replace(e.json, "6.1.0", "6.2.0", 1) }, ReasonSignature},
		"imzasız":        {func(e *updateEnv) { e.json = manifestFor("6.1.0") }, ReasonSignature},
		"bozuk":          {func(e *updateEnv) { e.json = "<html>" }, ReasonSignature},
		"başka uygulama": {func(e *updateEnv) { e.json = signed(updateKey, `{"app":"x","version":"6.1.0"}`) }, ReasonSignature},
		"yol içeren":     {func(e *updateEnv) { e.json = signed(updateKey, `{"app":"remote-control","version":"../6.1"}`) }, ReasonSignature},
		"özet": {func(e *updateEnv) {
			e.json = signed(updateKey, strings.Replace(manifestFor("6.1.0"), hash(setupBody), hash("x"), 1))
		}, ReasonHash},
		"paket yok":        {func(e *updateEnv) { e.json = signed(updateKey, manifestFor("6.3.0")) }, ReasonDownload},
		"internet":         {func(e *updateEnv) { e.Base = "http://127.0.0.1:1/" }, ReasonOffline},
		"anahtarsız kopya": {func(e *updateEnv) { e.Key = "" }, ReasonUnsupported},
		"zayıf anahtar":    {func(e *updateEnv) { e.Key = spki(small) }, ReasonUnsupported},
		"eşzamanlı":        {func(e *updateEnv) { e.os.busy = true }, ReasonBusy},
		"imzası bozuk":     {func(e *updateEnv) { e.os.sigErr = errors.New("bozuk") }, ReasonSignature},
	} {
		t.Run(name, func(t *testing.T) {
			e := newUpdateEnv(t)
			tc.change(e)
			if err := e.Install(context.Background(), 3); ReasonOf(err) != tc.want || err == nil {
				t.Fatalf("hata = %v", err)
			}
			if len(e.starts) != 0 {
				t.Fatalf("başlatılan = %v", e.starts)
			}
			if left, _ := filepath.Glob(filepath.Join(e.Dir, "*.exe")); len(left) != 0 {
				t.Errorf("paket kaldı: %v", left)
			}
			if tc.want != ReasonBusy {
				if p := ReadUpdate(e.exe); p.Step != StepFailed || p.Reason != tc.want {
					t.Errorf("durum = %+v", p)
				}
			}
		})
	}
}

func TestGüncellemeBaşlatılamazsa(t *testing.T) {
	e := newUpdateEnv(t)
	e.err = errors.New("engellendi")
	if err := e.Install(context.Background(), 3); ReasonOf(err) != ReasonInstaller {
		t.Fatal(err)
	}
	if ReadUpdate(e.exe).Reopen(3, time.Now()) {
		t.Error("başlamayan güncelleme uygulamayı açar")
	}
}

// Ortak örnek (protocol/vectors/update): installer/ReleaseTool.java üretti, Kotlin de okur.
func TestGüncellemeVektörü(t *testing.T) {
	dir := filepath.Join("..", "..", "..", "protocol", "vectors", "update")
	raw, err := os.ReadFile(filepath.Join(dir, "update.json"))
	if err != nil {
		t.Fatal(err)
	}
	pub, err := os.ReadFile(filepath.Join(dir, "public_key.txt"))
	if err != nil {
		t.Fatal(err)
	}
	key, err := parseReleaseKey(strings.TrimSpace(string(pub)))
	if err != nil {
		t.Fatal(err)
	}
	m, err := ParseManifest(raw, key)
	if err != nil || m.Version != "6.1.0" || m.Windows.Size != 5 || m.Windows.SHA256 != hash("setup") || m.Notes["en"] != "New: screen recording" {
		t.Fatalf("%+v %v", m, err)
	}
	if !strings.Contains(m.Notes["tr"], "\nDüzeltmeler") {
		t.Errorf("notlar = %q", m.Notes["tr"])
	}
}
