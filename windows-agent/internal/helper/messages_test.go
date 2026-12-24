package helper

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"testing"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeMessages struct {
	shown  map[string]string
	locked bool
	err    error
}

func (f *fakeMessages) Notify(id, name, text string) error {
	if f.err == nil {
		f.shown[id] = name + "|" + text
	}
	return f.err
}
func (f *fakeMessages) Clear(id string) { delete(f.shown, id) }
func (f *fakeMessages) Locked() bool    { return f.locked }

func TestMessages(t *testing.T) {
	f := &fakeMessages{shown: map[string]string{}}
	h := WithMessages(f, slog.New(slog.NewTextHandler(io.Discard, nil)), func(context.Context, string, json.RawMessage) (any, *protocol.Error) {
		return "sonraki", nil
	})
	call := func(method, params string) *protocol.Error {
		_, err := h(context.Background(), method, json.RawMessage(params))
		return err
	}
	if r, _ := h(context.Background(), "session.info", nil); r != "sonraki" {
		t.Fatal(r)
	}
	for _, c := range []struct {
		locked bool
		count  int
		text   string
		want   string
	}{
		{false, 1, "merhaba", "Tel|merhaba"},
		{false, 3, "merhaba", "Tel|3 yeni mesaj: merhaba"},
		{true, 1, "gizli", "Tel|Yeni mesaj"},
		{true, 3, "gizli", "Tel|3 yeni mesaj"},
	} {
		f.locked = c.locked
		p, _ := json.Marshal(map[string]any{"clientId": "a", "name": "Tel", "text": c.text, "count": c.count})
		if err := call("message.notify", string(p)); err != nil || f.shown["a"] != c.want {
			t.Errorf("%+v: %q %v", c, f.shown["a"], err)
		}
	}
	if err := call("message.clear", `{"clientId":"a"}`); err != nil || len(f.shown) != 0 {
		t.Fatal(err, f.shown)
	}
	if err := call("message.notify", `{}`); err == nil || err.Code != protocol.CodeInvalidParams {
		t.Fatal(err)
	}
	f.err = errors.New("x")
	if err := call("message.notify", `{"clientId":"a"}`); err == nil || err.Code != protocol.CodeUnavailable {
		t.Fatal(err)
	}
}
