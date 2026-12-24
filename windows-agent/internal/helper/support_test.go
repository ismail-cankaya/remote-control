package helper

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeSupport struct {
	locked, shown, ended atomic.Bool
	yes, timedOut        bool
	err                  error
	body                 string
	asked, indicated     int
	ticket               string
}

func (f *fakeSupport) Locked() bool { return f.locked.Load() }
func (f *fakeSupport) AskCall(body string, _ time.Duration) (bool, bool, error) {
	f.asked++
	f.body = body
	return f.yes, f.timedOut, f.err
}
func (f *fakeSupport) DismissCall() {}
func (f *fakeSupport) CallIndicator(active bool, _ string, _ []string) error {
	f.indicated++
	f.shown.Store(active && f.err == nil)
	return f.err
}
func (f *fakeSupport) CallIndicatorShown() bool      { return f.shown.Load() }
func (f *fakeSupport) CallEndPressed() bool          { return f.ended.Load() }
func (f *fakeSupport) NotifyCall(string, bool) error { return f.err }
func (f *fakeSupport) OpenCall(t string) error       { f.ticket = t; return f.err }
func (f *fakeSupport) KillApp() error                { return f.err }

func callSupport(t *testing.T, f *fakeSupport, method, params string) (string, *protocol.Error) {
	t.Helper()
	h := WithSupport(f, slog.New(slog.NewTextHandler(io.Discard, nil)), func(context.Context, string, json.RawMessage) (any, *protocol.Error) {
		return "next", nil
	})
	res, err := h(context.Background(), method, json.RawMessage(params))
	b, _ := json.Marshal(res)
	return string(b), err
}

func TestSupportConfirm(t *testing.T) {
	const params = `{"name":"Telefon","media":["pcMic","adminMic"],"timeoutMs":1000}`
	for _, c := range []struct {
		name string
		f    *fakeSupport
		want string
	}{
		{"kabul", &fakeSupport{yes: true}, `{"approved":true}`},
		{"ret", &fakeSupport{}, `{"approved":false,"reason":"rejected"}`},
		{"süre", &fakeSupport{timedOut: true}, `{"approved":false,"reason":"timeout"}`},
	} {
		if got, err := callSupport(t, c.f, "support.confirm", params); err != nil || got != c.want {
			t.Errorf("%s: %s %v", c.name, got, err)
		}
	}
	locked := &fakeSupport{yes: true}
	locked.locked.Store(true)
	if got, _ := callSupport(t, locked, "support.confirm", params); got != `{"approved":false,"reason":"locked"}` || locked.asked != 0 {
		t.Errorf("kilitliyken sorulmamalı: %s", got)
	}
	if _, err := callSupport(t, &fakeSupport{err: errors.New("x")}, "support.confirm", params); err == nil {
		t.Error("gösterilemeyen soru hata olmalı")
	}
	if got, _ := callSupport(t, &fakeSupport{}, "session.info", `{}`); got != `"next"` {
		t.Error(got)
	}
}

func TestCallQuestion(t *testing.T) {
	both := callQuestion("Telefon", []string{"pcMic", "adminMic"})
	if !strings.Contains(both, "mikrofonu açılır; Telefon sizi duyar") || !strings.Contains(both, "gelen sesi duyarsınız") {
		t.Error(both)
	}
	if q := callQuestion("", []string{"adminMic"}); strings.Contains(q, "mikrofonu") || !strings.HasPrefix(q, "Bağlı kumanda") {
		t.Error(q)
	}
}

func TestSupportIndicator(t *testing.T) {
	f := &fakeSupport{}
	f.locked.Store(true)
	if _, err := callSupport(t, f, "support.indicator", `{"active":true}`); err == nil || f.indicated != 0 {
		t.Error("kilit ekranında görüşme başlamamalı")
	}
	if _, err := callSupport(t, f, "support.indicator", `{"active":false}`); err != nil {
		t.Error("kapatma her zaman çalışmalı")
	}
	if _, err := callSupport(t, &fakeSupport{err: errors.New("x")}, "support.indicator", `{"active":true}`); err == nil {
		t.Error("açılmayan gösterge hata olmalı")
	}
}

func TestWatchCall(t *testing.T) {
	for want, set := range map[string]func(*fakeSupport){
		"user_ended":     func(f *fakeSupport) { f.ended.Store(true) },
		"locked":         func(f *fakeSupport) { f.locked.Store(true) },
		"indicator_lost": func(f *fakeSupport) { f.shown.Store(false) },
	} {
		f := &fakeSupport{}
		f.shown.Store(true)
		time.AfterFunc(20*time.Millisecond, func() { set(f) })
		if got := watchCall(context.Background(), f); got != want {
			t.Errorf("%s: %q", want, got)
		}
	}
	f := &fakeSupport{}
	f.shown.Store(true)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if got := watchCall(ctx, f); got != "" {
		t.Error(got)
	}
}

func TestSupportOpen(t *testing.T) {
	f := &fakeSupport{}
	if _, err := callSupport(t, f, "support.open", `{"ticket":"abc"}`); err != nil || f.ticket != "abc" {
		t.Error(f.ticket, err)
	}
	for _, bad := range []string{`{}`, `{"ticket":"` + strings.Repeat("x", 65) + `"}`} {
		if _, err := callSupport(t, f, "support.open", bad); err == nil {
			t.Error("geçersiz bilet", bad)
		}
	}
	if _, err := callSupport(t, f, "support.x", `{}`); err == nil {
		t.Error("bilinmeyen metot")
	}
}
