package helper

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeShade struct {
	view   *ShadeView
	err    error
	nofree bool
}

func (f *fakeShade) Show(v ShadeView) (bool, error) { f.view = &v; return true, f.err }
func (f *fakeShade) Wait(_ context.Context, r ShadeReply) ShadeInput {
	return ShadeInput{Password: r.State}
}
func (f *fakeShade) Hide() { f.view = nil }
func (f *fakeShade) Front() (FrontApp, bool) {
	return FrontApp{Keys: []string{"exe:a.exe"}, Name: "A"}, !f.nofree
}

func TestShadeHandler(t *testing.T) {
	f := &fakeShade{}
	h := ShadeHandler(f, slog.New(slog.NewTextHandler(io.Discard, nil)))
	call := func(m, p string) (any, *protocol.Error) { return h(context.Background(), m, json.RawMessage(p)) }
	if r, err := call("shade.show", `{"app":"Oyun","minutes":90,"ask":"pending"}`); err != nil || f.view.App != "Oyun" || r.(map[string]any)["asked"] != true {
		t.Fatal(err)
	}
	if s := f.view.title() + f.view.body(); !strings.Contains(s, "“Oyun” için bugünkü süre doldu") || !strings.Contains(s, "1 saat 30 dakika. Yeni süre gece yarısı") || !strings.Contains(s, "yanıt bekleniyor") {
		t.Errorf("yazı %q", s)
	}
	if s := (ShadeView{Minutes: 60}).body(); !strings.Contains(s, "Günlük sınır: 1 saat.") {
		t.Errorf("yazı %q", s)
	}
	if _, err := call("shade.show", `{}`); err == nil || err.Code != protocol.CodeInvalidParams {
		t.Error(err)
	}
	if r, _ := call("shade.wait", `{"state":"wrong","left":2}`); r.(ShadeInput).Password != "wrong" {
		t.Error("bekleyiş", r)
	}
	if s := (ShadeView{Password: "windows", Account: `PC\ismail`}).ask(); s != "ismail hesabının Windows şifresi" {
		t.Errorf("parola yazısı %q", s)
	}
	if _, err := call("shade.hide", `{}`); err != nil || f.view != nil {
		t.Error("kapanmadı")
	}
	if r, _ := call("shade.front", `{}`); r.(map[string]any)["app"].(FrontApp).Name != "A" {
		t.Error(r)
	}
	f.nofree = true
	if r, _ := call("shade.front", `{}`); r != struct{}{} {
		t.Error("masaüstü", r)
	}
	f.err = errors.New("x")
	if _, err := call("shade.show", `{"minutes":1}`); err == nil || err.Code != protocol.CodeUnavailable {
		t.Error(err)
	}
	if _, err := call("session.lock", `{}`); err == nil || err.Code != protocol.CodeUnknownMethod {
		t.Error("yalnız karartma metotları", err)
	}
}
