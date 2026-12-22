package driversetup

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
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

type fakeOS struct {
	version  string
	after    string // Run sonrası sürüm
	code     int
	sigErr   error
	busy     bool
	runs     [][]string
	atRun    func()
	released bool
}

func (f *fakeOS) Lock() (func(), bool)          { return func() { f.released = true }, !f.busy }
func (f *fakeOS) UsbipVersion() string          { return f.version }
func (f *fakeOS) CheckSignature(p string) error { return f.sigErr }
func (f *fakeOS) Run(p string, args ...string) (int, error) {
	f.runs = append(f.runs, append([]string{filepath.Base(p)}, args...))
	if f.atRun != nil {
		f.atRun()
	}
	f.version = f.after
	return f.code, nil
}

func hash(s string) string {
	h := sha256.Sum256([]byte(s))
	return hex.EncodeToString(h[:])
}

type env struct {
	*Installer
	os   *fakeOS
	hits []string
	exe  string
}

func newEnv(t *testing.T) *env {
	e := &env{os: &fakeOS{after: "0.9.8.1"}, exe: t.TempDir()}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		e.hits = append(e.hits, r.URL.Path)
		switch r.URL.Path {
		case "/usbip", "/viiper":
			w.Write([]byte(r.URL.Path))
		case "/stall":
			w.Header().Set("Content-Length", "10")
			w.Write([]byte("ab"))
			w.(http.Flusher).Flush()
			<-r.Context().Done()
		default:
			http.NotFound(w, r)
		}
	}))
	t.Cleanup(srv.Close)
	e.Installer = New(e.exe, e.os)
	e.Client = srv.Client()
	e.Usbip = Package{"0.9.8.1", srv.URL + "/usbip", hash("/usbip")}
	e.Viiper = Package{"0.10.1", srv.URL + "/viiper", hash("/viiper")}
	return e
}

func TestKurulum(t *testing.T) {
	e := newEnv(t)
	e.os.atRun = func() {
		if p, _ := readProgress(e.Dir); p.Step != StepInstall {
			t.Errorf("kurulum sırasında adım = %+v", p)
		}
		if fileHash(e.path(usbipSetup)) != e.Usbip.SHA256 {
			t.Error("denetlenmemiş dosya çalıştırıldı")
		}
	}
	restart, err := e.Install(context.Background())
	if err != nil || !restart || !e.os.released {
		t.Fatalf("restart=%v err=%v", restart, err)
	}
	if len(e.os.runs) != 1 || !slices.Contains(e.os.runs[0], "/NORESTART") || !slices.Contains(e.os.runs[0], "/VERYSILENT") {
		t.Fatalf("çalıştırılan = %v", e.os.runs)
	}
	if _, err := os.Stat(e.path(usbipSetup)); err == nil {
		t.Error("kurulum dosyası kaldı")
	}
	now := time.Now()
	s := ReadStatus(e.exe, e.os.version, false, now.Add(-time.Hour))
	if !s.Installed || !s.Restart || s.Step != StepDone {
		t.Fatalf("durum = %+v", s)
	}
	if s := ReadStatus(e.exe, e.os.version, false, now.Add(time.Hour)); s.Restart || !s.Installed {
		t.Fatalf("yeniden başlatınca = %+v", s)
	}
	// İkinci kez: hiçbir şey indirilmez, çalıştırılmaz; bekleyen yeniden başlatma unutulmaz.
	e.hits = nil
	if restart, err := e.Install(context.Background()); err != nil || restart || len(e.hits) != 0 || len(e.os.runs) != 1 {
		t.Fatalf("ikinci kurulum: %v %v %v", restart, err, e.hits)
	}
	if s := ReadStatus(e.exe, e.os.version, false, now.Add(-time.Hour)); !s.Restart {
		t.Fatal("yeniden başlatma gereği unutuldu")
	}
}

func TestHatalardaSürücüyeDokunulmaz(t *testing.T) {
	for name, tc := range map[string]struct {
		change func(e *env)
		want   string
	}{
		"özet":     {func(e *env) { e.Usbip.SHA256 = hash("başka") }, ReasonHash},
		"imza":     {func(e *env) { e.os.sigErr = errors.New("bozuk") }, ReasonSignature},
		"404":      {func(e *env) { e.Usbip.URL += "x" }, ReasonDownload},
		"internet": {func(e *env) { e.Usbip.URL = "http://127.0.0.1:1/x" }, ReasonOffline},
		"takılma": {func(e *env) {
			e.stall = 100 * time.Millisecond
			e.Usbip.URL = strings.Replace(e.Usbip.URL, "usbip", "stall", 1)
		}, ReasonOffline},
		"eşzamanlı": {func(e *env) { e.os.busy = true }, ReasonBusy},
	} {
		t.Run(name, func(t *testing.T) {
			e := newEnv(t)
			tc.change(e)
			if _, err := e.Install(context.Background()); ReasonOf(err) != tc.want {
				t.Fatalf("hata = %v", err)
			}
			if len(e.os.runs) != 0 {
				t.Fatal("kurulum programı çalıştı")
			}
			if tc.want == ReasonBusy {
				return // süren kurulumun durumu ezilmez
			}
			if _, err := os.Stat(e.path(ViiperExe)); err == nil {
				t.Error("yarım kurulumda VIIPER yerleşti")
			}
			if s := ReadStatus(e.exe, "", false, time.Now()); s.Installed || s.Step != StepFailed || s.Reason != tc.want {
				t.Fatalf("durum = %+v", s)
			}
		})
	}
}

func TestKurulumProgramıHatası(t *testing.T) {
	for _, code := range []int{0, 1} { // 0: "bitti" dedi ama sürücü yok
		e := newEnv(t)
		e.os.code, e.os.after = code, ""
		if restart, err := e.Install(context.Background()); restart || ReasonOf(err) != ReasonInstaller {
			t.Fatalf("kod %d: %v %v", code, restart, err)
		}
	}
}

func TestDahaYeniSürücüKorunur(t *testing.T) {
	e := newEnv(t)
	e.os.version = "0.9.9.0"
	if restart, err := e.Install(context.Background()); err != nil || restart || len(e.os.runs) != 0 {
		t.Fatalf("%v %v", restart, err)
	}
	for have, want := range map[string]bool{"": true, "0.9.7.8": true, "0.9.8": true, "0.9.8.1": false, "0.9.10.0": false, "1.0": false, "x": true} {
		if older(have, "0.9.8.1") != want {
			t.Errorf("older(%q) != %v", have, want)
		}
	}
}

// Sabit adresler https ve resmî depolardandır; özetler tam uzunluktadır.
func TestSabitPaketler(t *testing.T) {
	for _, p := range []Package{Usbip, Viiper} {
		if len(p.SHA256) != 64 || !strings.HasPrefix(p.URL, "https://github.com/") || !strings.Contains(p.URL, p.Version) {
			t.Errorf("paket = %+v", p)
		}
	}
}
