package server

import (
	"context"
	"encoding/json"
	"net/http/httptest"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/support"
)

// callDesk, görüşmenin bilgisayardaki yüzünün sahtesidir.
type callDesk struct {
	asked   chan struct{}
	answer  chan bool
	tickets chan string
	end     chan string

	mu    sync.Mutex
	shown bool
}

func (d *callDesk) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	b, _ := json.Marshal(params)
	var p struct {
		Active bool   `json:"active"`
		Ticket string `json:"ticket"`
	}
	_ = json.Unmarshal(b, &p)
	switch method {
	case "support.confirm":
		d.asked <- struct{}{}
		if <-d.answer {
			return json.RawMessage(`{"approved":true,"media":["pcMic","adminMic"]}`), nil
		}
		return json.RawMessage(`{"approved":false,"reason":"rejected"}`), nil
	case "support.ready":
		return json.RawMessage(`{"locked":false}`), nil
	case "support.dismiss":
		d.answer <- false
	case "support.indicator":
		d.mu.Lock()
		d.shown = p.Active
		d.mu.Unlock()
	case "support.open":
		d.tickets <- p.Ticket
	case "support.watch":
		select {
		case r := <-d.end:
			return json.RawMessage(`{"reason":"` + r + `"}`), nil
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(20 * time.Millisecond):
			return json.RawMessage(`{"reason":""}`), nil
		}
	}
	return json.RawMessage(`{}`), nil
}

func (d *callDesk) visible() bool { d.mu.Lock(); defer d.mu.Unlock(); return d.shown }

type callEnv struct {
	*env
	desk *callDesk
	m    *support.Manager
	pc   *client // masaüstü uygulaması
	set  *fakeSettings
	sc   *streamingScreen
	az   *authz.Manager
}

type streamingScreen struct {
	fakeScreen
	on bool
}

func (s *streamingScreen) Active() bool { return s.on }

func newCallEnv(t *testing.T) *callEnv {
	t.Helper()
	ce := &callEnv{desk: &callDesk{asked: make(chan struct{}, 1), answer: make(chan bool, 1), tickets: make(chan string, 1), end: make(chan string, 1)},
		sc: &streamingScreen{fakeScreen: fakeScreen{available: true}}}
	e, a, set := managedEnv(t, func(d *ControlDeps) {
		ce.az = d.Authz
		ce.m = support.New(support.Options{Helper: func() support.Caller { return ce.desk }, Record: SupportRecord(d.Authz),
			LeaveTimeout: 100 * time.Millisecond, Second: time.Millisecond})
		d.Support, d.Screen = ce.m, ce.sc
		d.AllowDirectCall = func() bool { return ce.set.AllowDirectCall() }
	})
	ce.env, ce.set = e, set
	t.Cleanup(ce.m.Stop)
	srv := httptest.NewServer(a.Handler())
	t.Cleanup(srv.Close)
	pc, err := (&adminEnv{env: e, admin: a, aurl: "ws" + strings.TrimPrefix(srv.URL, "http") + "/admin"}).dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	ce.pc = pc
	return ce
}

const callSDP = "v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nc=IN IP4 0.0.0.0\r\na=mid:0\r\na=sendonly\r\n"

func (ce *callEnv) request(c *client, media ...string) string {
	ce.t.Helper()
	r := resultOf(ce.t, c.call("support.request", map[string]any{"media": media}))
	<-ce.desk.asked
	return r["callId"].(string)
}

// start görüşmeyi kabul ettirir ve bağlar.
func (ce *callEnv) start(c *client) string {
	ce.t.Helper()
	id := ce.request(c, "pcMic")
	ce.desk.answer <- true
	ticket := <-ce.desk.tickets
	if !ce.desk.visible() {
		ce.t.Fatal("uygulama göstergeden önce açıldı")
	}
	r := resultOf(ce.t, ce.pc.call("support.join", map[string]any{"ticket": ticket}))
	if r["callId"] != id || r["name"] != "telefon" {
		ce.t.Fatalf("join = %v", r)
	}
	resultOf(ce.t, ce.pc.call("support.connected", map[string]any{"callId": id}))
	for dataOf(ce.t, c.waitEvent("support.state"))["state"] != "active" {
	}
	return id
}

func TestCallThroughBothChannels(t *testing.T) {
	ce := newCallEnv(t)
	c, other := ce.pairedClient("telefon"), ce.pairedClient("tablet")
	// Yönetici Modu istenmez (7.9.0); bilgisayarda sorulur.
	id := ce.start(c)
	resultOf(t, ce.pc.call("support.offer", map[string]any{"callId": id, "sdp": callSDP}))
	if dataOf(t, c.waitEvent("support.offer"))["sdp"] != callSDP {
		t.Fatal("teklif")
	}
	answer := strings.Replace(callSDP, "sendonly", "recvonly", 1)
	if got := reasonOf(t, other.call("support.answer", map[string]any{"callId": id, "sdp": answer})); got != "no_call" {
		t.Fatalf("başka kumanda araya giremez: %q", got)
	}
	if got := reasonOf(t, other.call("support.end", map[string]any{"callId": id})); got != "no_call" {
		t.Fatalf("başka kumanda bitiremez: %q", got)
	}
	if got := reasonOf(t, c.call("support.answer", map[string]any{"callId": id, "sdp": strings.Replace(callSDP, "sendonly", "sendrecv", 1)})); got != "media_not_allowed" {
		t.Fatalf("kabul edilmeyen ortam: %q", got)
	}
	resultOf(t, c.call("support.answer", map[string]any{"callId": id, "sdp": answer}))
	ce.pc.waitEvent("support.answer")

	ce.desk.end <- "user_ended"
	if got := dataOf(t, c.waitEvent("support.ended"))["reason"]; got != "user_ended" {
		t.Fatal(got)
	}
	ce.pc.waitEvent("support.ended")
	if !ce.desk.visible() {
		t.Fatal("uygulama kapatana dek gösterge durmalı")
	}
	resultOf(t, ce.pc.call("support.left", map[string]any{"callId": id}))
	waitFor(t, func() bool { return !ce.m.Active() && !ce.desk.visible() })

	rows, _, err := ce.az.Audit().List(context.Background(), audit.Filter{Limit: 50})
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, r := range rows {
		if strings.HasPrefix(r.Action, "support.") {
			got = append(got, r.ClientName+" "+r.Action+" "+r.Result+" "+r.Detail)
		}
	}
	slices.Reverse(got)
	want := []string{"telefon support.request allowed ",
		"telefon support.accept allowed pcMic", "telefon support.end allowed user_ended"}
	if !slices.Equal(got, want) {
		t.Fatalf("günlük = %q", got)
	}
}

func TestCallRequestRules(t *testing.T) {
	ce := newCallEnv(t)
	c, other := ce.pairedClient("telefon"), ce.pairedClient("tablet")
	c.elevate()
	other.elevate()
	ce.sc.on = true // ekran yayını görüşmeye engel değildir
	for _, media := range [][]string{{}, {"x"}} {
		if got := errorOf(t, c.call("support.request", map[string]any{"media": media})).Code; got != "invalid_params" {
			t.Fatalf("%v: %s", media, got)
		}
	}
	ce.request(c, "pcMic")
	// Soru açıkken hiçbir kumanda tuş ya da tıklama gönderemez; kendi isteğini kabul edemez.
	for _, who := range []*client{c, other} {
		for _, m := range []string{"input.send", "input.keys"} {
			if got := reasonOf(t, who.call(m, map[string]any{"keys": []string{"Enter"}})); got != "prompting" {
				t.Errorf("%s: %q", m, got)
			}
		}
	}
	if got := reasonOf(t, other.call("support.request", map[string]any{"media": []string{"pcMic"}})); got != "busy" {
		t.Fatalf("ikinci istek: %q", got)
	}
	ce.desk.answer <- false
	if got := dataOf(t, c.waitEvent("support.ended"))["reason"]; got != "rejected" {
		t.Fatal(got)
	}
	waitFor(t, func() bool { return !ce.m.Active() })
	if got := reasonOf(t, c.call("support.request", map[string]any{"media": []string{"pcMic"}})); got != "cooldown" {
		t.Fatalf("hemen yeniden: %q", got)
	}
	if got := reasonOf(t, ce.pc.call("support.join", map[string]any{"ticket": ""})); got != "no_call" {
		t.Fatalf("biletsiz: %q", got)
	}
}

func TestCallEndsWithItsConnections(t *testing.T) {
	t.Run("telefon koptu", func(t *testing.T) {
		ce := newCallEnv(t)
		c := ce.pairedClient("telefon").elevate()
		ce.start(c)
		c.c.CloseNow()
		if got := dataOf(t, ce.pc.waitEvent("support.ended"))["reason"]; got != "connection" {
			t.Fatal(got)
		}
	})
	t.Run("eşleşme kaldırıldı", func(t *testing.T) {
		ce := newCallEnv(t)
		c := ce.pairedClient("telefon").elevate()
		ce.start(c)
		go ce.control.CloseClient("telefon")
		ce.pc.waitEvent("support.ended")
	})
	t.Run("uygulama kapandı", func(t *testing.T) {
		ce := newCallEnv(t)
		c := ce.pairedClient("telefon").elevate()
		ce.start(c)
		ce.pc.c.CloseNow()
		if got := dataOf(t, c.waitEvent("support.ended"))["reason"]; got != "app_closed" {
			t.Fatal(got)
		}
		waitFor(t, func() bool { return !ce.m.Active() && !ce.desk.visible() })
	})
	t.Run("sıkı modda yetki bitti", func(t *testing.T) {
		ce := newCallEnv(t)
		ce.set.strict.Store(true)
		c := ce.pairedClient("telefon").elevate()
		id := ce.start(c)
		resultOf(t, c.call("elevation.end", map[string]any{}))
		if got := dataOf(t, c.waitEvent("support.ended"))["reason"]; got != "admin_required" {
			t.Fatal(got)
		}
		if got := reasonOf(t, c.call("support.end", map[string]any{"callId": id})); got != "no_call" {
			t.Fatalf("bitirme sıkı modda serbesttir: %q", got)
		}
	})
}

// Sormadan başlama iki koşula birden bağlıdır: isteyenin Yönetici Modu ve bilgisayarın ayarı.
func TestDirectCallNeedsBoth(t *testing.T) {
	for _, tc := range []struct{ admin, allowed bool }{{false, false}, {true, false}, {false, true}, {true, true}} {
		ce := newCallEnv(t)
		c := ce.pairedClient("telefon")
		if tc.admin {
			c.elevate()
		}
		_ = ce.set.SetAllowDirectCall(tc.allowed)
		resultOf(t, c.call("support.request", map[string]any{"media": []string{"pcMic"}}))
		select {
		case <-ce.desk.asked:
			if tc.admin && tc.allowed {
				t.Error("soruldu")
			}
			ce.desk.answer <- false
		case <-ce.desk.tickets:
			if !tc.admin || !tc.allowed {
				t.Errorf("sorulmadan başladı: %+v", tc)
			}
		case <-time.After(5 * time.Second):
			t.Fatal("yanıt yok")
		}
	}
}

func TestCallRequestInStrictMode(t *testing.T) {
	ce := newCallEnv(t)
	ce.set.strict.Store(true)
	c := ce.pairedClient("telefon")
	if got := reasonOf(t, c.call("support.request", map[string]any{"media": []string{"pcMic"}})); got != "admin_required" {
		t.Fatalf("sıkı modda yetki gerekir: %q", got)
	}
}

// Yayın ve görüşme birlikte sürer; ekleme sorusu açıkken uzaktan giriş kesiktir.
func TestAddWhileWatching(t *testing.T) {
	ce := newCallEnv(t)
	c := ce.pairedClient("telefon")
	id := ce.start(c)
	resultOf(t, c.call("screen.start", map[string]any{}))
	add := map[string]any{"callId": id, "media": []string{"pcCam"}}
	resultOf(t, c.call("support.add", add))
	<-ce.desk.asked
	if got := reasonOf(t, c.call("input.send", map[string]any{"keys": []string{"Enter"}})); got != "prompting" {
		t.Fatalf("soru uzaktan yanıtlanabilir: %q", got)
	}
	ce.desk.answer <- false
	if got := dataOf(t, c.waitEvent("support.addDeclined"))["reason"]; got != "rejected" || !ce.m.Active() {
		t.Fatal(got)
	}
	if got := reasonOf(t, c.call("support.add", add)); got != "cooldown" {
		t.Fatal(got)
	}
	resultOf(t, c.call("screen.stop", map[string]any{}))
	if !ce.m.Active() {
		t.Fatal("yayın kapanınca görüşme bitmemeli")
	}
}

func TestAddWithoutPrompt(t *testing.T) {
	ce := newCallEnv(t)
	c := ce.pairedClient("telefon").elevate()
	id := ce.start(c)
	_ = ce.set.SetAllowDirectCall(true)
	if r := resultOf(t, c.call("support.add", map[string]any{"callId": id, "media": []string{"pcCam"}})); r["seconds"] != float64(5) {
		t.Fatal(r)
	}
	if got := dataOf(t, c.waitEvent("support.media"))["added"]; len(got.([]any)) != 1 || len(ce.desk.asked) != 0 {
		t.Fatal(got)
	}
}
