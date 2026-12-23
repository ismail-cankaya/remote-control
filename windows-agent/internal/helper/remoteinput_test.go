package helper

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeInj struct {
	mu   sync.Mutex
	log  []string
	fail error
}

func (f *fakeInj) add(format string, a ...any) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.fail != nil {
		return f.fail
	}
	f.log = append(f.log, fmt.Sprintf(format, a...))
	return nil
}
func (f *fakeInj) take() string {
	f.mu.Lock()
	defer f.mu.Unlock()
	s := strings.Join(f.log, "|")
	f.log = nil
	return s
}
func (f *fakeInj) Move(x, y int) error              { return f.add("move") }
func (f *fakeInj) MoveBy(dx, dy int) error          { return f.add("by %d,%d", dx, dy) }
func (f *fakeInj) Button(b string, down bool) error { return f.add("%s %v", b, down) }
func (f *fakeInj) Wheel(dx, dy int) error           { return f.add("wheel %d,%d", dx, dy) }
func (f *fakeInj) Key(vk, _ uint16, _, down bool) error {
	return f.add("key %x %v", vk, down)
}
func (f *fakeInj) Text(s string) error { return f.add("text %s", s) }

func TestRemoteInput(t *testing.T) {
	f := &fakeInj{}
	r := NewRemoteInput(f, slog.New(slog.NewTextHandler(io.Discard, nil)))
	r.idle = 40 * time.Millisecond
	h := WithRemoteInput(r, func(context.Context, string, json.RawMessage) (any, *protocol.Error) { return "next", nil })
	do := func(p string) *protocol.Error {
		_, err := h(context.Background(), "input.send", json.RawMessage(p))
		return err
	}
	if v, _ := h(context.Background(), "audio.get", nil); v != "next" {
		t.Fatal("diğer metot geçmedi")
	}

	if err := do(`{"events":[{"t":"moveBy","dx":3,"dy":-2},{"t":"button","b":"left","down":true},{"t":"button","b":"left","down":false},{"t":"text","s":"ğ"}]}`); err != nil {
		t.Fatal(err)
	}
	if got := f.take(); got != "by 3,-2|left true|left false|text ğ" {
		t.Fatal(got)
	}

	// Bir olay bozuksa hiçbiri uygulanmaz.
	for _, p := range []string{`{}`, `{"events":1}`, `{"events":[{"t":"wheel","dx":0,"dy":120},{"t":"yok"}]}`, `{"events":[{"t":"move","x":0,"y":0}]}`,
		`{"events":[` + strings.Repeat(`{"t":"releaseAll"},`, maxInputEvents) + `{"t":"releaseAll"}]}`} {
		if err := do(p); err == nil || err.Code != protocol.CodeInvalidParams {
			t.Errorf("%.60s: %v", p, err)
		}
	}
	if got := f.take(); got != "" {
		t.Fatal(got)
	}

	// Basılı tuş: boş istekler geldikçe kalır, kesilince bırakılır.
	_ = do(`{"events":[{"t":"key","code":"KeyA","down":true}]}`)
	for range 5 {
		time.Sleep(15 * time.Millisecond)
		_ = do(`{"events":[]}`)
	}
	if got := f.take(); got != "key 41 true" {
		t.Fatal(got)
	}
	time.Sleep(150 * time.Millisecond)
	if got := f.take(); got != "key 41 false" {
		t.Fatal(got)
	}

	f.fail = errors.New("kilitli")
	if err := do(`{"events":[{"t":"wheel","dx":0,"dy":120}]}`); err == nil || err.Code != protocol.CodeUnavailable || !strings.Contains(string(err.Data), "input_blocked") {
		t.Fatal(err)
	}
}
