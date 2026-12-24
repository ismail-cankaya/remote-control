package server

import (
	"context"
	"encoding/json"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/messaging"
	"remotecontrol/windows-agent/internal/protocol"
)

func testMessages(t *testing.T) *messaging.Store {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "mesaj.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	s, err := messaging.Open(d, nil)
	if err != nil {
		t.Fatal(err)
	}
	return s
}

// messageEnv iki kanalı mesaj deposuyla kurar; pc bilgisayardaki uygulamadır.
func messageEnv(t *testing.T) (e *env, pc *client, set *fakeSettings) {
	t.Helper()
	st := testMessages(t)
	e, a, set := managedEnv(t, func(d *ControlDeps) { d.Messages = st })
	srv := httptest.NewServer(a.Handler())
	t.Cleanup(srv.Close)
	pc, err := (&adminEnv{env: e, admin: a, aurl: "ws" + strings.TrimPrefix(srv.URL, "http") + "/admin"}).dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	return e, pc, set
}

func dataOf(t *testing.T, m protocol.Message) map[string]any {
	t.Helper()
	var r map[string]any
	if err := json.Unmarshal(m.Data, &r); err != nil {
		t.Fatal(err)
	}
	return r
}

func textsOf(r map[string]any) string {
	var out []string
	for _, m := range r["messages"].([]any) {
		out = append(out, m.(map[string]any)["text"].(string))
	}
	return strings.Join(out, ",")
}

func TestMessagesBothWays(t *testing.T) {
	e, pc, _ := messageEnv(t)
	phone, tablet := e.pairedClient("telefon"), e.pairedClient("tablet")
	send := map[string]any{"key": "k1", "text": "merhaba"}
	sent := resultOf(t, phone.call("message.send", send))["message"].(map[string]any)
	if sent["from"] != "client" || sent["read"] != false {
		t.Fatalf("mesaj = %v", sent)
	}
	ev := dataOf(t, pc.waitEvent("message.received"))
	if ev["clientId"] != "telefon" || ev["message"].(map[string]any)["text"] != "merhaba" {
		t.Fatalf("bilgisayara giden olay = %v", ev)
	}
	// Yanıtı kaybolan gönderim yinelenince ikinci mesaj ve ikinci olay oluşmaz.
	again := resultOf(t, phone.call("message.send", send))["message"].(map[string]any)
	if again["id"] != sent["id"] {
		t.Fatalf("yineleme yeni mesaj oldu: %v", again)
	}
	phone.waitEvent("message.received") // kendi gönderdiği, öteki bağlantıları için
	resultOf(t, pc.call("message.send", map[string]any{"clientId": "telefon", "key": "k1", "text": "selam"}))
	ev = dataOf(t, phone.waitEvent("message.received"))
	if ev["message"].(map[string]any)["text"] != "selam" || ev["clientId"] != nil {
		t.Fatalf("telefona giden olay = %v", ev)
	}
	r := resultOf(t, phone.call("message.list", map[string]any{}))
	if textsOf(r) != "merhaba,selam" || r["unread"] != float64(1) || r["more"] != false {
		t.Fatalf("liste = %v", r)
	}
	last := r["messages"].([]any)[1].(map[string]any)["id"]
	if r := resultOf(t, phone.call("message.read", map[string]any{"upTo": last})); r["unread"] != float64(0) {
		t.Fatalf("okuma = %v", r)
	}
	if ev := dataOf(t, pc.waitEvent("message.read")); ev["by"] != "client" || ev["upTo"] != last || ev["clientId"] != "telefon" {
		t.Fatalf("okundu olayı = %v", ev)
	}
	conv := resultOf(t, pc.call("message.conversations", map[string]any{}))["conversations"].([]any)
	if len(conv) != 2 {
		t.Fatalf("konuşmalar = %v", conv)
	}
	for _, c := range conv {
		c := c.(map[string]any)
		if phone := c["clientId"] == "telefon"; phone != (c["last"] != nil) || phone != (c["unread"] == float64(1)) {
			t.Errorf("konuşma = %v", c)
		}
	}

	// Başka kumanda ne listede ne olayda görür; clientId vermesi işe yaramaz.
	if r := resultOf(t, tablet.call("message.list", map[string]any{"clientId": "telefon"})); textsOf(r) != "" {
		t.Fatalf("tablet başkasının konuşmasını gördü: %v", r)
	}
	resultOf(t, tablet.call("message.read", map[string]any{"clientId": "telefon", "upTo": last}))
	for _, ev := range tablet.events {
		if strings.HasPrefix(ev.Event, "message.") {
			t.Fatalf("tablete giden olay = %+v", ev)
		}
	}
	if got := errorOf(t, tablet.call("message.conversations", map[string]any{})).Code; got != protocol.CodeUnknownMethod {
		t.Fatalf("uzaktan konuşma listesi: %s", got)
	}

	rows, _, err := e.control.d.Authz.Audit().List(context.Background(), audit.Filter{})
	if err != nil || len(rows) != 3 { // en eskisi dialAdmin'in Yönetici Modu
		t.Fatalf("günlük = %+v %v", rows, err)
	}
	for _, r := range rows[:2] {
		if r.Action != "message.send" || r.Detail != "" {
			t.Errorf("satır = %+v", r)
		}
	}
}

func TestMessageErrors(t *testing.T) {
	e, pc, _ := messageEnv(t)
	phone := e.pairedClient("telefon")
	for _, c := range []struct {
		who    *client
		method string
		params map[string]any
	}{
		{phone, "message.send", map[string]any{"key": "k", "text": " "}},
		{phone, "message.send", map[string]any{"key": "k", "text": strings.Repeat("a", 4001)}},
		{phone, "message.send", map[string]any{"text": "a"}},
		{phone, "message.list", map[string]any{"limit": 101}},
		{phone, "message.read", map[string]any{}},
		{pc, "message.send", map[string]any{"key": "k", "text": "a"}},
		{pc, "message.list", map[string]any{"clientId": "yok"}},
	} {
		if got := errorOf(t, c.who.call(c.method, c.params)).Code; got != protocol.CodeInvalidParams {
			t.Errorf("%s %v → %s", c.method, c.params, got)
		}
	}
}

func TestMessagesInStrictMode(t *testing.T) {
	e, pc, set := messageEnv(t)
	phone := e.pairedClient("telefon")
	_ = set.SetStrictMode(true)
	for _, m := range []string{"message.send", "message.list", "message.read"} {
		if got := reasonOf(t, phone.call(m, map[string]any{"key": "k", "text": "a", "upTo": 1})); got != "admin_required" {
			t.Errorf("%s → %q", m, got)
		}
	}
	// Bilgisayardaki kişi yazabilir; metin yetkisiz telefona olayla da gitmez.
	resultOf(t, pc.call("message.send", map[string]any{"clientId": "telefon", "key": "k", "text": "gizli"}))
	if ev := dataOf(t, phone.waitEvent("message.received")); len(ev) != 0 {
		t.Fatalf("sıkı modda olay = %v", ev)
	}
	phone.elevate()
	if r := resultOf(t, phone.call("message.list", map[string]any{})); textsOf(r) != "gizli" {
		t.Fatalf("liste = %v", r)
	}
}

func TestRevokedDeviceLosesConversation(t *testing.T) {
	e, pc, _ := messageEnv(t)
	phone := e.pairedClient("telefon")
	resultOf(t, phone.call("message.send", map[string]any{"key": "k", "text": "eski"}))
	pc.elevate()
	resultOf(t, pc.call("admin.devices.revoke", map[string]any{"clientId": "telefon"}))
	phone.expectClosed(3 * time.Second)
	phone = e.pairedClient("telefon")
	if r := resultOf(t, phone.call("message.list", map[string]any{})); textsOf(r) != "" {
		t.Fatalf("yeniden eşleşen cihaz eski konuşmayı gördü: %v", r)
	}
}
