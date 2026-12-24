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
	title, body string
	show        time.Duration
	err         error
}

func (f *fakeBalance) Idle() time.Duration { return 90 * time.Second }
func (f *fakeBalance) Sound() bool         { return true }
func (f *fakeBalance) ShowNotice(title, body string, d time.Duration) error {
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
	}
	for _, c := range []struct {
		params, title, part string
		show                time.Duration
	}{
		{`{"kind":"soon","leftSeconds":595,"action":"warn"}`, "Süre azalıyor", "10 dakika kaldı.", 20 * time.Second},
		{`{"kind":"soon","leftSeconds":58,"action":"lock"}`, "Süre azalıyor", "1 dakikadan az kaldı. Süre dolunca ekran kilitlenir", 20 * time.Second},
		{`{"kind":"over","action":"lock","inSeconds":60}`, "Süre doldu", "60 saniye sonra kilitlenecek", time.Minute},
		{`{"kind":"over","action":"warn"}`, "Süre doldu", "süreniz doldu.", 30 * time.Second},
	} {
		if _, err := call("balance.notice", c.params); err != nil {
			t.Fatal(err)
		}
		if f.title != c.title || !strings.Contains(f.body, c.part) || f.show != c.show {
			t.Errorf("%s → %q %q %v", c.params, f.title, f.body, f.show)
		}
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
