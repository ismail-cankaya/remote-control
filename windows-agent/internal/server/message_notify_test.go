package server

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/alerts"
	"remotecontrol/windows-agent/internal/sysinfo"
)

func init() { messageNotifyDelay = 60 * time.Millisecond }

func (h *fakeHelper) of(method string) (out []string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for _, c := range h.calls {
		if c.method == method {
			out = append(out, c.params)
		}
	}
	return out
}

func TestMessageNotices(t *testing.T) {
	st := testMessages(t)
	helper := &fakeHelper{results: map[string]string{}, errs: map[string]error{}}
	sess := &fakeSession{changes: make(chan struct{}, 1)}
	var hub *alerts.Hub
	e, a, set := managedEnv(t, func(d *ControlDeps) {
		d.Messages, d.Session = st, sess
		hub = alerts.New(alerts.Options{
			Auth:  func(tok string) (string, bool) { return tok, true },
			Disks: func() []sysinfo.Disk { return nil }, Battery: func() *sysinfo.Battery { return nil },
			HideText: d.Authz.Strict,
		})
		d.MessageAlerts = hub
	})
	srv := httptest.NewServer(a.Handler())
	t.Cleanup(srv.Close)
	pc, err := (&adminEnv{env: e, admin: a, aurl: "ws" + strings.TrimPrefix(srv.URL, "http") + "/admin"}).dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	phone, other := e.pairedClient("telefon"), e.pairedClient("tablet")
	alertsOf := func(client string) []alerts.Alert {
		r := httptest.NewRequest(http.MethodGet, "/alerts?kinds=message&wait=0", nil)
		r.Header.Set("Authorization", "Bearer "+client)
		w := httptest.NewRecorder()
		hub.ServeHTTP(w, r)
		var out struct{ Alerts []alerts.Alert }
		if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil {
			t.Fatal(err)
		}
		return out.Alerts
	}
	send := func(c *client, p map[string]any) float64 {
		t.Helper()
		return resultOf(t, c.call("message.send", p))["message"].(map[string]any)["id"].(float64)
	}
	quiet := func() { time.Sleep(4 * messageNotifyDelay) }

	// Kimse oturum açmamışken gelen mesaj, oturum açılınca bir kez bildirilir.
	send(phone, map[string]any{"key": "1", "text": "merhaba\n  dünya"})
	quiet()
	sess.mu.Lock()
	sess.helper = helper
	sess.mu.Unlock()
	e.control.notifyAllMessages()
	e.control.notifyAllMessages()
	got := helper.of("message.notify")
	if len(got) != 1 || !strings.Contains(got[0], `"text":"merhaba dünya"`) || !strings.Contains(got[0], `"clientId":"telefon"`) {
		t.Fatalf("bildirim = %v", got)
	}
	// Yenisi sayıyla birlikte bildirilir; konuşma okununca kalkar.
	id := send(phone, map[string]any{"key": "2", "text": "orada mısın"})
	waitFor(t, func() bool { return len(helper.of("message.notify")) == 2 })
	if got := helper.of("message.notify")[1]; !strings.Contains(got, `"count":2`) {
		t.Fatal(got)
	}
	before := len(helper.of("message.clear"))
	pc.call("message.read", map[string]any{"clientId": "telefon", "upTo": id})
	waitFor(t, func() bool { return len(helper.of("message.clear")) == before+1 })
	// Açık konuşma hemen okur: bildirim çıkmaz.
	id = send(phone, map[string]any{"key": "3", "text": "hızlı"})
	pc.call("message.read", map[string]any{"clientId": "telefon", "upTo": id})
	quiet()
	if got := helper.of("message.notify"); len(got) != 2 {
		t.Fatalf("okunan mesaj bildirildi: %v", got)
	}

	// Telefona: uyarı yalnız o kumandaya gider ve okununca kalkar.
	send(pc, map[string]any{"clientId": "telefon", "key": "a", "text": "yanıt"})
	id = send(pc, map[string]any{"clientId": "telefon", "key": "b", "text": strings.Repeat("ş", 500)})
	waitFor(t, func() bool { l := alertsOf("telefon"); return len(l) == 1 && l[0].Count == 2 })
	al := alertsOf("telefon")[0]
	if al.Kind != "message" || float64(al.MessageID) != id || len([]rune(al.Text)) != maxNoticeText {
		t.Fatalf("uyarı = %+v", al)
	}
	if l := alertsOf("tablet"); len(l) != 0 {
		t.Fatalf("başka cihaza gitti: %v", l)
	}
	set.strict.Store(true)
	if l := alertsOf("telefon"); len(l) != 1 || l[0].Text != "" {
		t.Fatalf("sıkı modda metin gitti: %+v", l)
	}
	set.strict.Store(false)
	phone.call("message.read", map[string]any{"upTo": id})
	waitFor(t, func() bool { return len(alertsOf("telefon")) == 0 })

	// Eşleşme kaldırılınca iki bildirim de kalkar.
	send(other, map[string]any{"key": "x", "text": "ben"})
	send(pc, map[string]any{"clientId": "tablet", "key": "y", "text": "sen"})
	waitFor(t, func() bool { return len(alertsOf("tablet")) == 1 && len(helper.of("message.notify")) == 3 })
	pc.call("admin.devices.revoke", map[string]any{"clientId": "tablet"})
	waitFor(t, func() bool {
		return len(alertsOf("tablet")) == 0 && strings.Contains(fmt.Sprint(helper.of("message.clear")), "tablet")
	})
}
