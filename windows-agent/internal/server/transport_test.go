package server

import (
	"crypto/tls"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/protocol"
)

// overBluetooth, aynı sunucunun Bluetooth kapısına bağlanan ortamdır.
func overBluetooth(t *testing.T, e *env) *env {
	t.Helper()
	srv := httptest.NewUnstartedServer(e.control.BluetoothHandler())
	srv.TLS = &tls.Config{Certificates: []tls.Certificate{e.id.Cert}}
	srv.StartTLS()
	t.Cleanup(srv.Close)
	b := *e
	b.srv, b.url = srv, "wss"+strings.TrimPrefix(srv.URL, "https")+"/ws"
	return &b
}

func hello(t *testing.T, c *client, token string) {
	t.Helper()
	if r := resultOf(t, c.call("hello", map[string]any{"protocolVersion": 1, "token": token})); r["paired"] != true {
		t.Fatalf("hello = %v", r)
	}
}

func TestBluetoothYetenekVeRet(t *testing.T) {
	pe := newPCEnv(t, true)
	tok := pairViaQR(t, pe.env)
	bt := overBluetooth(t, pe.env)
	c := bt.dial()
	hello(t, c, tok)
	r := resultOf(t, c.call("device.capabilities", map[string]any{}))
	cp, _ := caps(t, r)
	if r["transport"] != "bluetooth" || cp["audio.volume"] != "available" || cp["power.lock"] != "available" ||
		cp["clipboard.imageRead"] != capTransport || cp["fs.read"] == "available" || cp["screen.view"] == "available" {
		t.Fatalf("yetenekler = %v", r)
	}
	for _, m := range []string{"fs.roots", "screen.start", "gamepad.start", "clipboard.image", "clipboard.setImage", "media.art"} {
		if got := c.call(m, map[string]any{}); got.Error == nil || got.Error.Code != protocol.CodeTransportUnsupported {
			t.Errorf("%s = %+v", m, got)
		}
	}
	if got := c.call("power.state", map[string]any{}); got.Error != nil {
		t.Fatalf("retten sonra bağlantı: %+v", got.Error)
	}
	// Ağ bağlantısı etkilenmez.
	lan := pe.env.dial()
	hello(t, lan, tok)
	r = resultOf(t, lan.call("device.capabilities", map[string]any{}))
	if cp, _ := caps(t, r); r["transport"] != "lan" || cp["clipboard.imageRead"] == capTransport {
		t.Fatalf("ağ yetenekleri = %v", r)
	}
}

func TestBluetoothUyarilar(t *testing.T) {
	bt := overBluetooth(t, newEnv(t, func(d *ControlDeps) {
		d.Alerts = http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusTeapot) })
	}))
	r, err := pinnedClient(bt.id.Fingerprint).Get(bt.srv.URL + "/alerts")
	if err != nil {
		t.Fatal(err)
	}
	r.Body.Close()
	if r.StatusCode != http.StatusTeapot {
		t.Fatalf("/alerts = %d", r.StatusCode)
	}
}

func TestBluetoothKapaliYollar(t *testing.T) {
	bt := overBluetooth(t, newEnv(t, nil))
	for _, p := range []string{"/files/x", "/audio/x", "/"} {
		r, err := pinnedClient(bt.id.Fingerprint).Get(bt.srv.URL + p)
		if err != nil {
			t.Fatal(err)
		}
		r.Body.Close()
		if r.StatusCode != http.StatusForbidden {
			t.Errorf("%s = %d", p, r.StatusCode)
		}
	}
}

func TestBluetoothEslesmemisVeIptal(t *testing.T) {
	pe := newPCEnv(t, true)
	bt := overBluetooth(t, pe.env)
	c := bt.dial()
	c.call("hello", map[string]any{"protocolVersion": 1})
	if got := c.call("power.lock", map[string]any{}); got.Error == nil || got.Error.Code != protocol.CodeUnauthorized {
		t.Fatalf("eşleşmemiş = %+v", got)
	}
	// Eşleştirme Bluetooth'tan da aynı koşullarla yapılır.
	tok := pairViaQR(t, bt)
	d, _ := pe.store.FindByToken(tok)
	c = bt.dial()
	hello(t, c, tok)
	if !pe.control.OnBluetooth(d.ClientID) || pe.control.OnBluetooth("baska") {
		t.Fatal("Bluetooth'tan bağlı olduğu bilinmiyor")
	}
	pe.control.CloseClient(d.ClientID)
	if _, err := c.read(3e9); err == nil {
		t.Fatal("iptal edilen bağlantı açık")
	}
}

func TestBluetoothMesajSiniri(t *testing.T) {
	pe := newPCEnv(t, true)
	tok := pairViaQR(t, pe.env)
	c := overBluetooth(t, pe.env).dial()
	hello(t, c, tok)
	c.nextID++
	c.sendRaw(`{"v":1,"type":"request","id":99,"method":"power.state","params":{"x":"` + strings.Repeat("a", maxBluetoothMessage) + `"}}`)
	if _, err := c.read(3e9); err == nil {
		t.Fatal("sınırı aşan mesaj kabul edildi")
	}
}

func TestDeviceInfoYollari(t *testing.T) {
	addr := ""
	e := newEnv(t, func(d *ControlDeps) {
		d.BluetoothAddress = func() string { return addr }
		d.LANAddress = func() (string, int, error) { return "192.168.1.5", 47800, nil }
	})
	c := e.dial()
	hello(t, c, pairViaQR(t, e))
	r := resultOf(t, c.call("device.info", map[string]any{}))
	if _, ok := r["bluetoothAddress"]; ok || r["lanAddress"].(map[string]any)["host"] != "192.168.1.5" {
		t.Fatalf("info = %v", r)
	}
	addr = "C0:FF:EE:00:00:01"
	if r := resultOf(t, c.call("device.info", map[string]any{})); r["bluetoothAddress"] != addr {
		t.Fatalf("info = %v", r)
	}
}
