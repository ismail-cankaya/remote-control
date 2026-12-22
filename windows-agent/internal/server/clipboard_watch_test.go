package server

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/clipboard"
)

// watchHelper `clipboard.wait`i gerçek [clipboard.Changes] ile yanıtlar.
type watchHelper struct {
	*fakeHelper
	changes *clipboard.Changes
}

func (h *watchHelper) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	if method != "clipboard.wait" {
		return h.fakeHelper.Call(ctx, method, params)
	}
	c := h.changes.Wait(ctx, params.(map[string]any)["after"].(uint64))
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	return json.RawMessage(fmt.Sprintf(`{"id":%d,"local":%v,"image":%v}`, c.ID, c.Local, c.Image)), nil
}

func TestClipboardWatch(t *testing.T) {
	allowed := make(chan bool, 1)
	allowed <- true
	allow := func() bool { v := <-allowed; allowed <- v; return v }
	pe := newPCEnvWith(t, false, func(d *ControlDeps) { d.AllowClipboard = allow })
	h := &watchHelper{pe.helper, clipboard.NewChanges()}
	pe.sess.set(h)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	local := make(chan string, 10)
	go pe.control.WatchClipboard(ctx, func(kind string) { local <- kind })

	c, quiet := pe.paired(), pe.paired()
	if r := resultOf(t, c.call("clipboard.watch", map[string]any{})); len(r) != 0 {
		t.Fatalf("değişiklik yokken = %v", r)
	}
	// Art arda değişiklikler tek olaya iner; olay içerik taşımaz.
	h.changes.Mark(false)
	h.changes.Mark(true)
	ev := c.waitEvent("clipboard.changed")
	var data map[string]string
	if err := json.Unmarshal(ev.Data, &data); err != nil || len(data) != 2 || data["id"] == "" || data["kind"] != "text" {
		t.Fatalf("olay = %s", ev.Data)
	}
	if k := <-local; k != "text" {
		t.Fatalf("yerel haber = %s", k)
	}
	r := resultOf(t, quiet.call("clipboard.watch", map[string]any{}))
	if r["id"] != data["id"] || r["ageMs"].(float64) < 0 {
		t.Fatalf("son değişiklik = %v", r)
	}
	h.changes.MarkImage()
	if ev := c.waitEvent("clipboard.changed"); !strings.Contains(string(ev.Data), `"kind":"image"`) {
		t.Fatalf("görsel olayı = %s", ev.Data)
	}
	if k := <-local; k != "image" {
		t.Fatalf("yerel haber = %s", k)
	}
	// Uzaktan yazılan metin haber verilmez ve eski kopyalamayı geçersiz kılar.
	h.changes.Mark(false)
	time.Sleep(3 * clipboardSettle)
	if r := resultOf(t, c.call("clipboard.watch", map[string]any{})); len(r) != 0 || len(local) != 0 {
		t.Fatalf("uzak yazmadan sonra = %v, yerel haber %d", r, len(local))
	}
	// İzin kapalıyken de.
	<-allowed
	allowed <- false
	h.changes.Mark(true)
	time.Sleep(3 * clipboardSettle)
	if e := errorOf(t, c.call("clipboard.watch", map[string]any{})); !strings.Contains(string(e.Data), "clipboard_not_allowed") {
		t.Fatalf("hata = %+v", e)
	}
	if len(local) != 0 || pe.control.clip.id != "" {
		t.Fatal("izin kapalıyken haber verildi")
	}
}
