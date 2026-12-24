package server

import (
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
)

func TestAuditNeedsAdminMode(t *testing.T) {
	e := newEnv(t, nil)
	c := e.pairedClient("telefon")
	for m, p := range map[string]any{"audit.list": map[string]any{}, "audit.verify": map[string]any{}} {
		if got := reasonOf(t, c.call(m, p)); got != "admin_required" {
			t.Errorf("%s yetkisiz: %q", m, got)
		}
	}
	if got := reasonOf(t, c.call("audit.list", map[string]any{"before": 5})); got != "admin_required" {
		t.Errorf("sonraki sayfa yetkisiz: %q", got)
	}
	c.elevate()
	r := resultOf(t, c.call("audit.list", map[string]any{"result": "denied"}))
	rows := r["entries"].([]any)
	if len(rows) != 3 || rows[0].(map[string]any)["detail"] != "admin_required" || rows[0].(map[string]any)["clientName"] != "telefon" {
		t.Fatalf("reddedilenler = %v", rows)
	}
	if cl := r["clients"].([]any); len(cl) != 1 || cl[0].(map[string]any)["id"] != "c:telefon" {
		t.Fatalf("cihazlar = %v", cl)
	}
}

// Sonraki sayfalar günlüğe yazılmaz; ilk okuma yazılır.
func TestAuditPagingDoesNotFillLog(t *testing.T) {
	e := newEnv(t, nil)
	c := e.pairedClient("telefon")
	c.elevate()
	for range 4 {
		resultOf(t, c.call("audit.verify", map[string]any{}))
	}
	first := resultOf(t, c.call("audit.list", map[string]any{"limit": 2}))
	if first["more"] != true {
		t.Fatalf("ilk sayfa = %v", first)
	}
	rows := first["entries"].([]any)
	if rows[0].(map[string]any)["action"] != "audit.list" {
		t.Fatalf("okuma yazılmadı: %v", rows[0])
	}
	before := rows[1].(map[string]any)["id"].(float64)
	next := resultOf(t, c.call("audit.list", map[string]any{"limit": 100, "before": before}))
	if next["more"] != false || next["clients"] != nil || len(next["entries"].([]any)) != 4 { // elevation.begin + 3 doğrulama
		t.Fatalf("sonraki sayfa = %v", next)
	}
	again := resultOf(t, c.call("audit.list", map[string]any{"limit": 1}))
	if id := again["entries"].([]any)[0].(map[string]any)["id"].(float64); id != before+2 {
		t.Fatalf("sayfalar günlüğe yazıldı: %v", id)
	}
}

func TestAuditVerifyWithKnownMark(t *testing.T) {
	e := newEnv(t, nil)
	c := e.pairedClient("telefon")
	c.elevate()
	r := resultOf(t, c.call("audit.verify", map[string]any{}))
	if r["ok"] != true || r["last"] == nil {
		t.Fatalf("doğrulama = %v", r)
	}
	last := r["last"].(map[string]any)
	if r := resultOf(t, c.call("audit.verify", map[string]any{"known": last})); r["ok"] != true {
		t.Fatalf("bilinen özet = %v", r)
	}
	last["hash"] = "00" + last["hash"].(string)[2:]
	r = resultOf(t, c.call("audit.verify", map[string]any{"known": last}))
	if r["ok"] != false || r["problems"].([]any)[0].(map[string]any)["kind"] != "rewritten" {
		t.Fatalf("yanlış özet = %v", r)
	}
	for _, p := range []map[string]any{{"known": map[string]any{"id": 1, "hash": "zz"}}} {
		if got := errorOf(t, c.call("audit.verify", p)).Code; got != protocol.CodeInvalidParams {
			t.Errorf("%v → %s", p, got)
		}
	}
	for _, p := range []map[string]any{{"limit": 500}, {"result": "x"}, {"from": "dün"}} {
		if got := errorOf(t, c.call("audit.list", p)).Code; got != protocol.CodeInvalidParams {
			t.Errorf("%v → %s", p, got)
		}
	}
}

func TestAuditUnavailableWithoutLog(t *testing.T) {
	e := newEnv(t, func(d *ControlDeps) {
		d.Authz = testAuthz(t, func(o *authz.Options) { o.Audit = nil })
	})
	c := e.pairedClient("telefon")
	r := resultOf(t, c.call("device.capabilities", map[string]any{}))
	if s := r["capabilities"].(map[string]any)["admin.audit"]; s == "available" {
		t.Fatalf("admin.audit = %v", s)
	}
	if got := reasonOf(t, c.call("audit.list", map[string]any{})); got != "admin_required" {
		t.Fatalf("audit.list = %q", got)
	}
}
