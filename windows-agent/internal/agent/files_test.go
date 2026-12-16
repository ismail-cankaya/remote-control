package agent

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/coder/websocket"
	"github.com/coder/websocket/wsjson"

	"remotecontrol/windows-agent/internal/fsops"
)

// runAgent ajanı başlatır; durdurma işlevi ve Ready döner.
func runAgent(t *testing.T, opt Options) Ready {
	t.Helper()
	ready := make(chan Ready, 1)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	opt.SecDir = testSecDir(t)
	opt.DryRunPower = true
	opt.ListenAddr, opt.AdminAddr, opt.DisableMDNS = "127.0.0.1:0", "127.0.0.1:0", true
	opt.OnReady = func(r Ready) { ready <- r }
	go func() { done <- Run(ctx, quiet, opt) }()
	t.Cleanup(func() { cancel(); <-done })
	select {
	case r := <-ready:
		return r
	case err := <-done:
		t.Fatalf("Run erken döndü: %v", err)
	case <-time.After(10 * time.Second):
		t.Fatal("ajan hazır olmadı")
	}
	return Ready{}
}

func pinned(fp [32]byte) *http.Client {
	return &http.Client{Transport: &http.Transport{TLSClientConfig: &tls.Config{InsecureSkipVerify: true,
		VerifyPeerCertificate: func(raw [][]byte, _ [][]*x509.Certificate) error {
			if sha256.Sum256(raw[0]) != fp {
				return errors.New("parmak izi")
			}
			return nil
		}}}}
}

// pairQR, QR sırrıyla eşleşip token döner.
func pairQR(t *testing.T, r Ready) string {
	t.Helper()
	o, err := r.Pairing.Start()
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	ws, _, err := websocket.Dial(ctx, fmt.Sprintf("wss://127.0.0.1:%d/ws", r.Port), &websocket.DialOptions{HTTPClient: pinned(r.Identity.Fingerprint)})
	if err != nil {
		t.Fatal(err)
	}
	defer ws.Close(websocket.StatusNormalClosure, "")
	const phone = "7f3c9a2e-0b1d-4c5e-9f8a-1a2b3c4d5e6f"
	call := func(id int, method string, params map[string]any) map[string]any {
		if err := wsjson.Write(ctx, ws, map[string]any{"id": id, "method": method, "params": params}); err != nil {
			t.Fatal(err)
		}
		var resp struct {
			Result map[string]any  `json:"result"`
			Error  json.RawMessage `json:"error"`
		}
		if err := wsjson.Read(ctx, ws, &resp); err != nil || resp.Error != nil {
			t.Fatalf("%s: %v %s", method, err, resp.Error)
		}
		return resp.Result
	}
	call(1, "hello", map[string]any{"protocolVersion": 1, "deviceId": phone, "deviceName": "Test", "platform": "android", "appVersion": "0.1.0"})
	res := call(2, "pairing.claim", map[string]any{"secret": o.QRSecret, "clientId": phone, "clientName": "Test", "platform": "android"})
	return res["token"].(string)
}

// Ajanın veri klasörü (kimlik anahtarı, paired.json) telefondan indirilemez.
func TestDataDirForbidden(t *testing.T) {
	data := t.TempDir() + `\RemoteControl`
	r := runAgent(t, Options{DataDir: data})
	tok := pairQR(t, r)
	hc := pinned(r.Identity.Fingerprint)
	get := func(p string) int {
		req, _ := http.NewRequest("GET", fmt.Sprintf("https://127.0.0.1:%d/files/download?%s", r.Port, url.Values{"path": {p}}.Encode()), nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		resp, err := hc.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		resp.Body.Close()
		return resp.StatusCode
	}
	if s := get(filepath.Join(data, "paired.json")); s != http.StatusForbidden {
		t.Errorf("paired.json → %d, want 403", s)
	}
	other := filepath.Join(t.TempDir(), "serbest.txt")
	os.WriteFile(other, []byte("x"), 0o644)
	if s := get(other); s != http.StatusOK {
		t.Errorf("serbest dosya → %d, want 200", s)
	}
}

// Kurulum klasörü (çalışan ikili dosyalar) salt okunur; veri klasörü yasak.
func TestFileSystemRoots(t *testing.T) {
	data := t.TempDir() + `\RemoteControl`
	os.MkdirAll(data, 0o755)
	os.WriteFile(filepath.Join(data, "paired.json"), []byte("{}"), 0o600)
	fs := fileSystem(Options{DataDir: data})
	if _, err := fs.Resolve(filepath.Join(data, "paired.json"), false); !errors.Is(err, fsops.ErrForbidden) {
		t.Errorf("veri klasörü: %v", err)
	}
	exe, _ := os.Executable()
	if _, err := fs.ResolveEntry(exe, true); !errors.Is(err, fsops.ErrForbidden) {
		t.Errorf("kurulum klasörüne yazma: %v", err)
	}
	if _, err := fs.Resolve(exe, false); err != nil {
		t.Errorf("kurulum klasöründen okuma: %v", err)
	}
	box := t.TempDir()
	if _, err := fileSystem(Options{DataDir: data, FSAllowed: []string{box}}).Resolve(exe, false); !errors.Is(err, fsops.ErrForbidden) {
		t.Errorf("izinli kök dışı: %v", err)
	}
}

func TestDisableFSHasNoFiles(t *testing.T) {
	r := runAgent(t, Options{DataDir: t.TempDir() + `\RemoteControl`, DisableFS: true})
	resp, err := pinned(r.Identity.Fingerprint).Get(fmt.Sprintf("https://127.0.0.1:%d/files/download?path=C:%%5C", r.Port))
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusNotFound {
		t.Errorf("DisableFS iken /files → %d", resp.StatusCode)
	}
}

func TestLastLoggedOnProfileExists(t *testing.T) {
	p, ok := lastLoggedOnProfile()
	if !ok {
		t.Skip("son oturum açan kullanıcı kaydı yok")
	}
	if fi, err := os.Stat(p); err != nil || !fi.IsDir() {
		t.Errorf("profil = %q: %v", p, err)
	}
}
