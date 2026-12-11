package server

import (
	"context"
	"crypto/rand"
	"encoding/base64"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/protocol"
)

func TestFirstMessageMustBeHello(t *testing.T) {
	e := newEnv(t, nil)
	c := e.dial()
	m := c.call("device.info", map[string]any{})
	if err := errorOf(t, m); err.Code != protocol.CodeInvalidMessage {
		t.Fatalf("code = %s", err.Code)
	}
	c.expectClosed(3 * time.Second)
}

func TestHelloVersionMismatchCloses(t *testing.T) {
	e := newEnv(t, nil)
	c := e.dial()
	m := c.call("hello", map[string]any{"protocolVersion": 2, "deviceId": phoneID, "deviceName": "x", "platform": "android", "appVersion": "9"})
	if err := errorOf(t, m); err.Code != protocol.CodeUnsupportedVersion {
		t.Fatalf("code = %s", err.Code)
	}
	c.expectClosed(3 * time.Second)
}

func TestHelloTimeoutCloses(t *testing.T) {
	e := newEnv(t, func(d *ControlDeps) { d.HelloTimeout = 100 * time.Millisecond })
	c := e.dial()
	start := time.Now()
	c.expectClosed(3 * time.Second)
	if time.Since(start) > 2*time.Second {
		t.Fatal("hello zaman aşımı çok geç")
	}
}

func TestHelloReturnsAgentInfo(t *testing.T) {
	e := newEnv(t, nil)
	r := e.dial().hello("")
	if r["paired"] != false || r["deviceId"] != e.id.DeviceID || r["platform"] != "windows" || r["protocolVersion"] != float64(1) {
		t.Fatalf("hello = %v", r)
	}
	if _, ok := r["tokenRejected"]; ok {
		t.Fatal("token verilmediyse tokenRejected olmamalı")
	}
}

func TestUnpairedCannotCallDeviceInfo(t *testing.T) {
	e := newEnv(t, nil)
	c := e.dial()
	c.hello("")
	if err := errorOf(t, c.call("device.info", map[string]any{})); err.Code != protocol.CodeUnauthorized {
		t.Fatalf("code = %s", err.Code)
	}
	if err := errorOf(t, c.call("foo.bar", map[string]any{})); err.Code != protocol.CodeUnknownMethod {
		t.Fatalf("code = %s", err.Code)
	}
}

func TestQRClaimThenReconnectWithToken(t *testing.T) {
	e := newEnv(t, nil)
	o, _ := e.pairing.Start()
	c := e.dial()
	c.hello("")
	r := resultOf(t, c.call("pairing.claim", claimParams(o.QRSecret)))
	tok, _ := r["token"].(string)
	if len(tok) != 43 || r["deviceId"] != e.id.DeviceID || r["deviceName"] != "Çalışma Masası PC" {
		t.Fatalf("claim = %v", r)
	}
	// Aynı bağlantı artık eşleşmiş.
	resultOf(t, c.call("device.info", map[string]any{}))

	c2 := e.dial()
	if h := c2.hello(tok); h["paired"] != true {
		t.Fatalf("token'lı hello = %v", h)
	}
	info := resultOf(t, c2.call("device.info", map[string]any{}))
	if info["deviceName"] != "Çalışma Masası PC" || info["osVersion"] != "Windows test" || info["appVersion"] != "0.1.0" || info["platform"] != "windows" {
		t.Fatalf("device.info = %v", info)
	}
	if d := e.store.List(); len(d) != 1 || d[0].Name != "Test Telefonu" {
		t.Fatalf("depo = %+v", d)
	}
}

func TestWrongSecretReturnsRemaining(t *testing.T) {
	e := newEnv(t, nil)
	e.pairing.Start()
	c := e.dial()
	c.hello("")
	err := errorOf(t, c.call("pairing.claim", claimParams("yanlis")))
	if err.Code != protocol.CodeUnauthorized || !strings.Contains(string(err.Data), `"remainingAttempts":4`) {
		t.Fatalf("hata = %+v %s", err, err.Data)
	}
}

func b64(b []byte) string { return base64.RawURLEncoding.EncodeToString(b) }

func TestSASFlowEndToEnd(t *testing.T) {
	e := newEnv(t, nil)
	o, _ := e.pairing.Start()
	c := e.dial()
	c.hello("")
	begin := resultOf(t, c.call("pairing.begin", map[string]any{"code": o.Code, "clientId": phoneID, "clientName": "Test Telefonu", "platform": "android"}))
	commit, err := base64.RawURLEncoding.DecodeString(begin["commitment"].(string))
	if err != nil || len(commit) != 32 {
		t.Fatalf("commitment = %v", begin)
	}
	nc := make([]byte, 32)
	rand.Read(nc)
	rev := resultOf(t, c.call("pairing.reveal", map[string]any{"nonce": b64(nc)}))
	na, _ := base64.RawURLEncoding.DecodeString(rev["nonce"].(string))
	if got := pairing.Commitment(na); string(got[:]) != string(commit) {
		t.Fatal("taahhüt Na ile uyuşmuyor")
	}
	clientSAS := pairing.SAS(na, nc, e.id.Fingerprint, phoneID) // kumanda TLS'te gördüğü parmak iziyle hesaplar

	ev := <-e.pairing.Events()
	if ev.Kind != pairing.EventSASPending || ev.SAS != clientSAS {
		t.Fatalf("PC'deki SAS %q, kumandadaki %q", ev.SAS, clientSAS)
	}
	go func() { time.Sleep(50 * time.Millisecond); e.pairing.Decide(true) }()
	r := resultOf(t, c.call("pairing.confirm", map[string]any{}))
	if tok, _ := r["token"].(string); len(tok) != 43 {
		t.Fatalf("confirm = %v", r)
	}
	resultOf(t, c.call("device.info", map[string]any{}))
}

func TestSASRejectedReturnsUnauthorized(t *testing.T) {
	e := newEnv(t, nil)
	o, _ := e.pairing.Start()
	c := e.dial()
	c.hello("")
	resultOf(t, c.call("pairing.begin", map[string]any{"code": o.Code, "clientId": phoneID, "clientName": "T", "platform": "android"}))
	resultOf(t, c.call("pairing.reveal", map[string]any{"nonce": b64(make([]byte, 32))}))
	e.pairing.Decide(false)
	if err := errorOf(t, c.call("pairing.confirm", map[string]any{})); err.Code != protocol.CodeUnauthorized {
		t.Fatalf("code = %s", err.Code)
	}
}

func TestConfirmTimeoutIsUnavailable(t *testing.T) {
	e := newEnv(t, func(d *ControlDeps) { d.ConfirmTimeout = 100 * time.Millisecond })
	o, _ := e.pairing.Start()
	c := e.dial()
	c.hello("")
	resultOf(t, c.call("pairing.begin", map[string]any{"code": o.Code, "clientId": phoneID, "clientName": "T", "platform": "android"}))
	resultOf(t, c.call("pairing.reveal", map[string]any{"nonce": b64(make([]byte, 32))}))
	if err := errorOf(t, c.call("pairing.confirm", map[string]any{})); err.Code != protocol.CodeUnavailable {
		t.Fatalf("code = %s", err.Code)
	}
}

func TestRevealWithoutBeginIsInvalidParams(t *testing.T) {
	e := newEnv(t, nil)
	e.pairing.Start()
	c := e.dial()
	c.hello("")
	if err := errorOf(t, c.call("pairing.reveal", map[string]any{"nonce": b64(make([]byte, 32))})); err.Code != protocol.CodeInvalidParams {
		t.Fatalf("code = %s", err.Code)
	}
}

func TestDisconnectDuringSASEndsFlow(t *testing.T) {
	e := newEnv(t, nil)
	o, _ := e.pairing.Start()
	c := e.dial()
	c.hello("")
	resultOf(t, c.call("pairing.begin", map[string]any{"code": o.Code, "clientId": phoneID, "clientName": "T", "platform": "android"}))
	c.c.Close(websocket.StatusNormalClosure, "")
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		if _, _, err := e.pairing.Begin(o.Code, pairing.Client{ID: "x"}); err == pairing.ErrNoSession {
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatal("bağlantı kopunca SAS akışı bitmeliydi")
}

func pairViaQR(t *testing.T, e *env) string {
	t.Helper()
	o, _ := e.pairing.Start()
	c := e.dial()
	c.hello("")
	r := resultOf(t, c.call("pairing.claim", claimParams(o.QRSecret)))
	c.c.Close(websocket.StatusNormalClosure, "")
	return r["token"].(string)
}

func TestRevokedTokenRejected(t *testing.T) {
	e := newEnv(t, nil)
	tok := pairViaQR(t, e)
	live := e.dial()
	live.hello(tok)
	e.store.Remove(phoneID)
	e.control.CloseClient(phoneID)
	live.expectClosed(3 * time.Second)

	c := e.dial()
	h := c.hello(tok)
	if h["paired"] != false || h["tokenRejected"] != true {
		t.Fatalf("iptal edilmiş token: %v", h)
	}
	if err := errorOf(t, c.call("device.info", map[string]any{})); err.Code != protocol.CodeUnauthorized {
		t.Fatalf("code = %s", err.Code)
	}
}

func TestAttemptsNotResetByReconnect(t *testing.T) {
	e := newEnv(t, nil)
	o, _ := e.pairing.Start()
	for round := 0; round < 2; round++ {
		c := e.dial()
		c.hello("")
		n := 3 - round // önce 3, sonra 2 yanlış deneme
		for i := 0; i < n; i++ {
			errorOf(t, c.call("pairing.claim", claimParams("yanlis")))
		}
		c.c.Close(websocket.StatusNormalClosure, "")
	}
	c := e.dial()
	c.hello("")
	if err := errorOf(t, c.call("pairing.claim", claimParams(o.QRSecret))); err.Code != protocol.CodeUnauthorized {
		t.Fatalf("5 hatadan sonra doğru sır da reddedilmeli: %s", err.Code)
	}
}

func TestOversizedFrameClosesConnection(t *testing.T) {
	e := newEnv(t, nil)
	c := e.dial()
	c.hello("")
	big := `{"id":9,"method":"a","params":{"s":"` + strings.Repeat("x", 2<<20) + `"}}`
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = c.c.Write(ctx, websocket.MessageText, []byte(big))
	c.expectClosed(3 * time.Second)
	e.dial().hello("") // sunucu ayakta
}

func TestDeepJSONIsInvalidMessage(t *testing.T) {
	e := newEnv(t, nil)
	c := e.dial()
	c.hello("")
	c.sendRaw(`{"id":5,"method":"a","params":{"a":` + strings.Repeat("[", 100) + strings.Repeat("]", 100) + `}}`)
	m, err := c.read(3 * time.Second)
	if err != nil {
		t.Fatal(err)
	}
	if e := errorOf(t, m); e.Code != protocol.CodeInvalidMessage {
		t.Fatalf("code = %s", e.Code)
	}
	// Bağlantı açık kalır: sonraki istek yanıtlanır.
	if e := errorOf(t, c.call("foo.bar", map[string]any{})); e.Code != protocol.CodeUnknownMethod {
		t.Fatalf("code = %s", e.Code)
	}
}

func TestRandomFramesDoNotCrash(t *testing.T) {
	e := newEnv(t, nil)
	c := e.dial()
	c.hello("")
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	for i := 0; i < 50; i++ {
		b := make([]byte, 1+i*37)
		rand.Read(b)
		typ := websocket.MessageText
		if i%2 == 1 {
			typ = websocket.MessageBinary
		}
		if err := c.c.Write(ctx, typ, b); err != nil {
			break // sunucu kapattıysa da kabul
		}
	}
	e.dial().hello("") // sunucu ayakta
}
