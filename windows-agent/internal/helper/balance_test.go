package helper

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeBalance struct {
	ask, asked  int64
	title, body string
	show        time.Duration
	err         error
}

func (f *fakeBalance) Idle() time.Duration { return 90 * time.Second }
func (f *fakeBalance) Sound() bool         { return true }
func (f *fakeBalance) Front() (FrontApp, bool) {
	return FrontApp{Keys: []string{"steam:42"}, Name: "Oyun"}, f.err == nil
}
func (f *fakeBalance) Resolve(id string) (FrontApp, error) {
	if id != "steam:42" {
		return FrontApp{}, ErrAppUnknown
	}
	return FrontApp{Keys: []string{id}, Name: "Oyun"}, nil
}
func (f *fakeBalance) Installed() ([]FrontApp, error) {
	return []FrontApp{{Keys: []string{"steam:42"}, Name: "Oyun"}}, f.err
}
func (f *fakeBalance) Asked() int64 { id := f.asked; f.asked = 0; return id }
func (f *fakeBalance) ShowNotice(title, body string, ask int64, d time.Duration) error {
	f.ask = ask
	f.title, f.body, f.show = title, body, d
	return f.err
}

func TestBalance(t *testing.T) {
	f := &fakeBalance{}
	h := WithBalance(f, slog.New(slog.NewTextHandler(io.Discard, nil)), func(context.Context, string, json.RawMessage) (any, *protocol.Error) {
		return "next", nil
	})
	call := func(method, params string) (any, *protocol.Error) {
		return h(context.Background(), method, json.RawMessage(params))
	}
	if r, _ := call("balance.activity", `{}`); r.(map[string]any)["idleSeconds"] != 90 || r.(map[string]any)["sound"] != true {
		t.Fatalf("etkinlik %v", r)
	} else if a := r.(map[string]any)["app"].(FrontApp); a.Name != "Oyun" || a.Keys[0] != "steam:42" {
		t.Fatalf("öndeki uygulama %v", a)
	}
	if r, err := call("balance.resolve", `{"id":"steam:42"}`); err != nil || r.(FrontApp).Name != "Oyun" {
		t.Fatal(r, err)
	}
	if r, err := call("balance.installed", ``); err != nil || len(r.(map[string]any)["apps"].([]FrontApp)) != 1 {
		t.Fatal(r, err)
	}
	for _, bad := range []string{`{}`, `{"id":"yok"}`} {
		if _, err := call("balance.resolve", bad); err == nil {
			t.Error(bad, "kabul edildi")
		}
	}
	for _, c := range []struct {
		params, title, part string
		show                time.Duration
	}{
		{`{"kind":"soon","leftSeconds":595,"action":"warn"}`, "Süre azalıyor", "10 dakika kaldı.", 20 * time.Second},
		{`{"kind":"soon","leftSeconds":58,"action":"lock"}`, "Süre azalıyor", "1 dakikadan az kaldı. Süre dolunca ekran kilitlenir", 20 * time.Second},
		{`{"kind":"over","action":"lock","inSeconds":60}`, "Süre doldu", "60 saniye sonra ekran kilitlenecek; işinizi", time.Minute},
		{`{"kind":"soon","leftSeconds":595,"action":"lock","app":"Oyun"}`, "Süre azalıyor", "Bugünkü “Oyun” sürenizin bitmesine 10 dakika kaldı. Süre dolunca bu uygulama öndeyken ekran", 20 * time.Second},
		{`{"kind":"over","action":"lock","inSeconds":60,"app":"Oyun"}`, "Süre doldu", "Uygulamayı kapatın; açık kalırsa 60 saniye sonra ekran kilitlenecek.", time.Minute},
		{`{"kind":"soon","leftSeconds":595,"action":"sleep"}`, "Süre azalıyor", "Süre dolunca bilgisayar uyur;", 20 * time.Second},
		{`{"kind":"over","action":"dim","inSeconds":60}`, "Süre doldu", "60 saniye sonra ekran karartılacak;", time.Minute},
		{`{"kind":"granted","leftSeconds":1800,"app":"Oyun"}`, "Ek süre verildi", "Bugün için 30 dakika eklendi (Oyun).", 20 * time.Second},
		{`{"kind":"denied"}`, "Ek süre verilmedi", "İsteğiniz reddedildi.", 20 * time.Second},
		{`{"kind":"over","action":"warn"}`, "Süre doldu", "süreniz doldu.", 30 * time.Second},
	} {
		if _, err := call("balance.notice", c.params); err != nil {
			t.Fatal(err)
		}
		if f.title != c.title || !strings.Contains(f.body, c.part) || f.show != c.show {
			t.Errorf("%s → %q %q %v", c.params, f.title, f.body, f.show)
		}
	}
	if _, err := call("balance.notice", `{"kind":"soon","leftSeconds":60,"ask":7}`); err != nil || f.ask != 7 {
		t.Fatal("ek süre düğmesi", err, f.ask)
	}
	f.asked = 7
	if r, _ := call("balance.activity", `{}`); r.(map[string]any)["ask"] != int64(7) {
		t.Fatal("istek iletilmedi", r)
	}
	if r, _ := call("balance.activity", `{}`); r.(map[string]any)["ask"] != nil {
		t.Fatal("istek iki kez iletildi")
	}
	if _, err := call("balance.notice", `{"kind":"x"}`); err == nil || err.Code != protocol.CodeInvalidParams {
		t.Fatal(err)
	}
	f.err = errors.New("pencere yok")
	if _, err := call("balance.notice", `{"kind":"over"}`); err == nil || err.Code != protocol.CodeUnavailable {
		t.Fatal(err)
	}
	if r, _ := call("session.info", `{}`); r != "next" {
		t.Fatal("öteki istek geçmedi")
	}
}

func TestHoursTexts(t *testing.T) {
	for want, n := range map[string]balanceNotice{
		"Kullanım saatinizin bitmesine 10 dakika kaldı. Süre dolunca ekran kilitlenir":   {Kind: "soon", Left: 600, Action: "lock", Hours: true},
		"Bilgisayar şu an kullanım saatleri dışında. 60 saniye sonra ekran karartılacak": {Kind: "over", In: 60, Action: "dim", Hours: true},
		"Bugün için 8 dakika eklendi.": {Kind: "granted", Left: 450, Hours: true},
	} {
		if _, body, _ := n.text(); !strings.HasPrefix(body, want) {
			t.Errorf("%q, beklenen %q", body, want)
		}
	}
	v := ShadeView{Hours: true, Until: "yarın 09:00", Ask: "denied"}
	if s := v.title() + " " + v.body(); !strings.Contains(s, "Kullanım saati doldu") || !strings.Contains(s, "yarın 09:00") || strings.Contains(s, "Günlük sınır") || !strings.Contains(s, "reddedildi") {
		t.Error(s)
	}
}
