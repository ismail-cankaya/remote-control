package helper

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/winlist"
)

type fakeApps struct {
	list      []apps.App
	ready     bool
	refreshes int
	icons     map[string][]byte
	iconWait  bool
	calls     []string
	err       error
	wins      []winlist.Window
}

func (f *fakeApps) Apps(refresh bool) ([]apps.App, bool) {
	if refresh {
		f.refreshes++
	}
	return f.list, f.ready
}
func (f *fakeApps) Icon(ctx context.Context, id string) ([]byte, error) {
	if f.iconWait && id == "yavaş" {
		<-ctx.Done()
		return nil, ctx.Err()
	}
	if id == "erken" {
		return nil, ErrAppsNotReady
	}
	b, ok := f.icons[id]
	if !ok {
		return nil, ErrAppUnknown
	}
	return b, nil
}
func (f *fakeApps) act(s string) error                 { f.calls = append(f.calls, s); return f.err }
func (f *fakeApps) Launch(id string) error             { return f.act("launch:" + id) }
func (f *fakeApps) Windows() ([]winlist.Window, error) { return f.wins, f.err }
func (f *fakeApps) ActivateWindow(id string) error     { return f.act("activate:" + id) }
func (f *fakeApps) CloseWindow(id string) error        { return f.act("close:" + id) }

func appsHandler(f *fakeApps) (ipc.Handler, *bytes.Buffer) {
	var log bytes.Buffer
	return WithApps(f, slog.New(slog.NewTextHandler(&log, nil)), Handler(&fakeOps{volume: 7}, 1, "u")), &log
}

func TestAppList(t *testing.T) {
	f := &fakeApps{}
	h, _ := appsHandler(f)
	if r, _ := call(t, h, "app.list", ""); r != `{"apps":[],"ready":false}` {
		t.Fatal(r)
	}
	f.ready = true
	f.list = []apps.App{{ID: "steam:1", Name: "Oyun", Source: "steam", Open: "steam://gizli", Dir: "C:\\gizli"}}
	r, _ := call(t, h, "app.list", `{"refresh":true}`)
	if r != `{"apps":[{"id":"steam:1","name":"Oyun","source":"steam"}],"ready":true}` || f.refreshes != 1 {
		t.Fatal(r, f.refreshes)
	}
	if _, e := call(t, h, "app.list", `{"refresh":"evet"}`); e == nil || e.Code != protocol.CodeInvalidParams {
		t.Fatal(e)
	}
	// Diğer metotlar eski işleyiciye gider.
	if r, _ := call(t, h, "audio.get", ""); !strings.Contains(r, `"volume":7`) {
		t.Fatal(r)
	}
	for _, m := range []string{"app.yok", "window.yok"} {
		if _, e := call(t, h, m, ""); e == nil || e.Code != protocol.CodeUnknownMethod {
			t.Fatal(m, e)
		}
	}
}

func TestAppIcons(t *testing.T) {
	f := &fakeApps{icons: map[string][]byte{"a": {1, 2, 3}, "b": nil, "büyük": make([]byte, 300<<10), "büyük2": make([]byte, 300<<10)}}
	h, _ := appsHandler(f)
	if r, _ := call(t, h, "app.icons", `{"ids":["a","b","erken","yok"]}`); r != `{"icons":{"a":"AQID","b":null,"yok":null}}` {
		t.Fatal(r)
	}
	r, _ := call(t, h, "app.icons", `{"ids":["a","büyük","büyük2"]}`)
	if !strings.Contains(r, `"büyük":`) || strings.Contains(r, "büyük2") || len(r) > 600<<10 {
		t.Fatalf("boyut sınırı: %d", len(r))
	}
	many, _ := json.Marshal(map[string]any{"ids": make([]string, 25)})
	for _, p := range []string{`{}`, `{"ids":[]}`, `{"ids":"a"}`, `{"ids":[""]}`, string(many)} {
		if _, e := call(t, h, "app.icons", p); e == nil || e.Code != protocol.CodeInvalidParams {
			t.Errorf("%.30s → %v", p, e)
		}
	}
	// Süre dolunca eldekiler döner, kalanlar yazılmaz.
	f.iconWait = true
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	res, perr := h(ctx, "app.icons", json.RawMessage(`{"ids":["yavaş","a"]}`))
	if b, _ := json.Marshal(res); perr != nil || string(b) != `{"icons":{}}` {
		t.Fatal(string(b), perr)
	}
}

func TestAppLaunch(t *testing.T) {
	f := &fakeApps{}
	h, log := appsHandler(f)
	if r, e := call(t, h, "app.launch", `{"id":"start:x","args":"--kötü"}`); e != nil || r != "{}" {
		t.Fatal(r, e)
	}
	if strings.Join(f.calls, ",") != "launch:start:x" || !strings.Contains(log.String(), "start:x") {
		t.Fatal(f.calls, log)
	}
	for err, code := range map[error]string{
		ErrAppUnknown:       protocol.CodeInvalidParams,
		ErrAppsNotReady:     protocol.CodeUnavailable,
		apps.ErrDenied:      protocol.CodePermissionDenied,
		errors.New("başka"): protocol.CodeUnavailable,
	} {
		f.err = err
		if _, e := call(t, h, "app.launch", `{"id":"a"}`); e == nil || e.Code != code {
			t.Errorf("%v → %v", err, e)
		}
	}
	n := len(f.calls)
	for _, p := range []string{`{}`, `{"id":""}`, `{"id":5}`, `{"id":"` + strings.Repeat("a", 513) + `"}`} {
		if _, e := call(t, h, "app.launch", p); e == nil || e.Code != protocol.CodeInvalidParams {
			t.Errorf("%.20s → %v", p, e)
		}
	}
	if len(f.calls) != n {
		t.Fatal("geçersiz parametreyle açma")
	}
}

func TestPencereMetotları(t *testing.T) {
	f := &fakeApps{wins: []winlist.Window{{ID: "1-2-3", Title: "Gizli belge", App: "Word", Active: true}}}
	h, log := appsHandler(f)
	if r, _ := call(t, h, "window.list", ""); r != `{"windows":[{"id":"1-2-3","title":"Gizli belge","app":"Word","active":true,"minimized":false}]}` {
		t.Fatal(r)
	}
	for _, m := range []string{"window.activate", "window.close"} {
		if r, e := call(t, h, m, `{"id":"1-2-3"}`); e != nil || r != "{}" {
			t.Fatal(r, e)
		}
	}
	if strings.Join(f.calls, ",") != "activate:1-2-3,close:1-2-3" {
		t.Fatal(f.calls)
	}
	for err, want := range map[error][2]string{
		winlist.ErrNotFound:      {protocol.CodeInvalidParams, ""},
		winlist.ErrElevated:      {protocol.CodePermissionDenied, "elevated_window"},
		winlist.ErrNotForeground: {protocol.CodeUnavailable, "not_foreground"},
	} {
		f.err = err
		_, e := call(t, h, "window.activate", `{"id":"1-2-3"}`)
		if e == nil || e.Code != want[0] || !strings.Contains(string(e.Data), want[1]) {
			t.Errorf("%v → %+v", err, e)
		}
	}
	if strings.Contains(log.String(), "Gizli belge") {
		t.Fatal("pencere başlığı günlüğe yazıldı")
	}
}
