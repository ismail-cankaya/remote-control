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
	bodies               []string
	answers              []bool // verilirse sırayla yanıtlar; yes yerine
	onAsk                func()
	asked, indicated     int
	ticket               string
}

func (f *fakeSupport) Locked() bool { return f.locked.Load() }
func (f *fakeSupport) AskCall(body string, _ time.Duration) (bool, bool, error) {
	f.asked++
	f.body = body
	f.bodies = append(f.bodies, body)
	if f.onAsk != nil {
		f.onAsk()
	}
	if len(f.answers) > 0 {
		yes := f.answers[0]
		f.answers = f.answers[1:]
		return yes, false, nil
	}
	return f.yes, f.timedOut, f.err
}
func (f *fakeSupport) DismissCall() {}
func (f *fakeSupport) CallIndicator(active bool, _ string, _ []string, _ int) error {
	f.indicated++
	f.shown.Store(active && f.err == nil)
	return f.err
}
func (f *fakeSupport) CallIndicatorShown() bool           { return f.shown.Load() }
func (f *fakeSupport) CallEndPressed() bool               { return f.ended.Load() }
func (f *fakeSupport) NotifyCall(string, bool, int) error { return f.err }
func (f *fakeSupport) OpenCall(t string) error            { f.ticket = t; return f.err }
func (f *fakeSupport) KillApp() error                     { return f.err }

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
		{"kabul", &fakeSupport{yes: true}, `{"approved":true,"media":["pcMic","adminMic"]}`},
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

func TestCallQuestions(t *testing.T) {
	q := callQuestions("Telefon", []string{"pcMic", "adminMic", "pcCam", "adminCam"})
	if len(q) != 2 {
		t.Fatal(q)
	}
	if b := q[0].body; !strings.Contains(b, "mikrofonu açılır, Telefon sizi duyar") || !strings.Contains(b, "gelen sesi duyarsınız") || strings.Contains(b, "kamera") {
		t.Error(b)
	}
	if b := q[1].body; !strings.Contains(b, "kamerası açılır, Telefon sizi görür") || !strings.Contains(b, "kamerasını görürsünüz") || strings.Contains(b, "mikrofon") {
		t.Error(b)
	}
	if q := callQuestions("", []string{"adminMic"}); len(q) != 1 || strings.Contains(q[0].body, "mikrofonu") || !strings.HasPrefix(q[0].body, "Bağlı kumanda") {
		t.Error(q)
	}
	if q := callQuestions("T", []string{"adminCam"}); len(q) != 1 || strings.Contains(q[0].body, "kamerası açılır") {
		t.Error(q)
	}
}

// Ses ve görüntü ayrı sorulur; biri reddedilince öteki kabul edilebilir.
func TestSupportConfirmSeparately(t *testing.T) {
	const params = `{"name":"Telefon","media":["pcMic","pcCam","adminCam"],"timeoutMs":1000}`
	for want, answers := range map[string][]bool{
		`{"approved":true,"media":["pcMic"]}`:                    {true, false},
		`{"approved":true,"media":["pcCam","adminCam"]}`:         {false, true},
		`{"approved":true,"media":["pcMic","pcCam","adminCam"]}`: {true, true},
		`{"approved":false,"reason":"rejected"}`:                 {false, false},
	} {
		f := &fakeSupport{answers: answers}
		if got, err := callSupport(t, f, "support.confirm", params); err != nil || got != want || f.asked != 2 {
			t.Errorf("%s: %s %v", want, got, err)
		}
	}
}

// İlk soru sırasında vazgeçilen istekte ikinci soru çıkmaz.
func TestSupportDismissBetweenQuestions(t *testing.T) {
	f := &fakeSupport{yes: true}
	h := WithSupport(f, slog.New(slog.NewTextHandler(io.Discard, nil)), nil)
	f.onAsk = func() {
		go func() { _, _ = h(context.Background(), "support.dismiss", json.RawMessage(`{}`)) }()
		time.Sleep(100 * time.Millisecond)
	}
	res, err := h(context.Background(), "support.confirm", json.RawMessage(`{"media":["pcMic","pcCam"],"timeoutMs":5000}`))
	if r, ok := res.(callResult); err != nil || !ok || r.Approved || f.asked != 1 {
		t.Fatalf("%+v %v, %d soru", res, err, f.asked)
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

func TestSupportReady(t *testing.T) {
	f := &fakeSupport{}
	if got, err := callSupport(t, f, "support.ready", `{}`); err != nil || got != `{"locked":false}` {
		t.Error(got, err)
	}
	f.locked.Store(true)
	if got, _ := callSupport(t, f, "support.ready", `{}`); got != `{"locked":true}` {
		t.Error(got)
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
