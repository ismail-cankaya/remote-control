package server

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

type env struct {
	t       *testing.T
	id      *identity.Identity
	store   *store.PairedStore
	pairing *pairing.Manager
	control *ControlServer
	srv     *httptest.Server
	url     string
}

var sharedIdentity *identity.Identity

func testIdentity(t *testing.T) *identity.Identity {
	t.Helper()
	if sharedIdentity == nil {
		id, err := identity.LoadOrCreate(t.TempDir())
		if err != nil {
			t.Fatal(err)
		}
		id.DeviceName = "Çalışma Masası PC"
		sharedIdentity = id
	}
	return sharedIdentity
}

func newEnv(t *testing.T, tweak func(*ControlDeps)) *env {
	t.Helper()
	id := testIdentity(t)
	st, err := store.Open(filepath.Join(t.TempDir(), "paired.json"))
	if err != nil {
		t.Fatal(err)
	}
	pm := pairing.NewManager(id.Fingerprint, time.Now, rand.Reader)
	d := ControlDeps{
		ID: id, Store: st, Pairing: pm,
		Log:        slog.New(slog.NewTextHandler(io.Discard, nil)),
		AppVersion: "0.1.0", OSVersion: "Windows test",
	}
	d.Authz = testAuthz(t, nil)
	if tweak != nil {
		tweak(&d)
	}
	cs := NewControlServer(d)
	srv := httptest.NewUnstartedServer(cs.Handler())
	srv.TLS = &tls.Config{Certificates: []tls.Certificate{id.Cert}}
	srv.StartTLS()
	t.Cleanup(srv.Close)
	return &env{t: t, id: id, store: st, pairing: pm, control: cs, srv: srv,
		url: "wss" + strings.TrimPrefix(srv.URL, "https") + "/ws"}
}

// pinnedClient, yalnız beklenen parmak izli sertifikayı kabul eden HTTP istemcisidir.
func pinnedClient(fp [32]byte) *http.Client {
	return &http.Client{Transport: &http.Transport{TLSClientConfig: &tls.Config{
		InsecureSkipVerify: true, // CA yok; doğrulama parmak iziyle
		VerifyPeerCertificate: func(raw [][]byte, _ [][]*x509.Certificate) error {
			if len(raw) == 0 || sha256.Sum256(raw[0]) != fp {
				return errors.New("parmak izi uyuşmuyor")
			}
			return nil
		},
	}}}
}

type client struct {
	t      *testing.T
	c      *websocket.Conn
	nextID int64
	events []protocol.Message
}

func (e *env) dial() *client {
	e.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	c, _, err := websocket.Dial(ctx, e.url, &websocket.DialOptions{HTTPClient: pinnedClient(e.id.Fingerprint)})
	if err != nil {
		e.t.Fatalf("dial: %v", err)
	}
	c.SetReadLimit(protocol.MaxMessageBytes)
	e.t.Cleanup(func() { c.CloseNow() })
	return &client{t: e.t, c: c}
}

func (c *client) sendRaw(raw string) {
	c.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := c.c.Write(ctx, websocket.MessageText, []byte(raw)); err != nil {
		c.t.Fatalf("write: %v", err)
	}
}

// read, sonraki mesajı okur; bağlantı kapanırsa err döner.
func (c *client) read(timeout time.Duration) (protocol.Message, error) {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	_, data, err := c.c.Read(ctx)
	if err != nil {
		return protocol.Message{}, err
	}
	return protocol.Decode(data)
}

// call, isteği gönderir ve aynı id'li yanıtı döner (aradaki olaylar saklanır).
func (c *client) call(method string, params any) protocol.Message {
	c.t.Helper()
	c.nextID++
	p, _ := json.Marshal(params)
	raw, err := protocol.Encode(protocol.Message{Kind: protocol.KindRequest, ID: c.nextID, Method: method, Params: p})
	if err != nil {
		c.t.Fatal(err)
	}
	c.sendRaw(string(raw))
	for {
		m, err := c.read(10 * time.Second)
		if err != nil {
			c.t.Fatalf("%s yanıtı okunamadı: %v", method, err)
		}
		if m.Kind == protocol.KindEvent {
			c.events = append(c.events, m)
			continue
		}
		if m.ID != c.nextID {
			c.t.Fatalf("beklenmeyen id %d (want %d)", m.ID, c.nextID)
		}
		return m
	}
}

func (c *client) hello(token string) map[string]any {
	c.t.Helper()
	p := map[string]any{"protocolVersion": 1, "deviceId": phoneID, "deviceName": "Test Telefonu", "platform": "android", "appVersion": "0.1.0"}
	if token != "" {
		p["token"] = token
	}
	return resultOf(c.t, c.call("hello", p))
}

const phoneID = "7f3c9a2e-0b1d-4c5e-9f8a-1a2b3c4d5e6f"

func resultOf(t *testing.T, m protocol.Message) map[string]any {
	t.Helper()
	if m.Kind != protocol.KindResponse {
		t.Fatalf("yanıt bekleniyordu, gelen: %+v %+v", m, m.Error)
	}
	var r map[string]any
	if err := json.Unmarshal(m.Result, &r); err != nil {
		t.Fatal(err)
	}
	return r
}

func errorOf(t *testing.T, m protocol.Message) *protocol.Error {
	t.Helper()
	if m.Kind != protocol.KindError {
		t.Fatalf("hata bekleniyordu, gelen: %+v (%s)", m, m.Result)
	}
	return m.Error
}

// expectClosed, bağlantının kısa sürede kapandığını doğrular.
func (c *client) expectClosed(within time.Duration) {
	c.t.Helper()
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		if _, err := c.read(time.Until(deadline)); err != nil {
			return
		}
	}
	c.t.Fatal("bağlantı kapanmadı")
}

func claimParams(secret string) map[string]any {
	return map[string]any{"secret": secret, "clientId": phoneID, "clientName": "Test Telefonu", "platform": "android"}
}

// testAuthz geçici veritabanıyla, sınama parolasını kabul eden Yönetici Modu kurar.
func testAuthz(t *testing.T, tweak func(*authz.Options)) *authz.Manager {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	l, err := audit.Open(d, nil)
	if err != nil {
		t.Fatal(err)
	}
	o := authz.Options{DB: d, Audit: l, Verifier: authz.FakeVerifier{}, ConsoleUser: authz.FakeConsoleUser}
	if tweak != nil {
		tweak(&o)
	}
	m, err := authz.NewManager(o)
	if err != nil {
		t.Fatal(err)
	}
	return m
}

// elevate bağlantıda Yönetici Modu'nu açar.
func (c *client) elevate() *client {
	c.t.Helper()
	if r := resultOf(c.t, c.call("elevation.begin", map[string]any{"password": authz.FakePassword})); r["active"] != true {
		c.t.Fatalf("elevation.begin = %v", r)
	}
	return c
}
