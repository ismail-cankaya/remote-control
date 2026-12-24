package helper

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// TestEnglishTexts, süre ve görüşme yazılarının İngilizcede Türkçe harf ya da biçim artığı
// bırakmadığını dener.
func TestEnglishTexts(t *testing.T) {
	t.Cleanup(func() { lang.Set(lang.Turkish) })
	next := func(context.Context, string, json.RawMessage) (any, *protocol.Error) { return "next", nil }
	h := WithLanguage(next)
	if r, _ := h(context.Background(), "session.lock", nil); r != "next" {
		t.Fatal("öteki istek iletilmedi")
	}
	if _, err := h(context.Background(), "language.set", json.RawMessage(`{"language":"de"}`)); err == nil {
		t.Fatal("bilinmeyen dil kabul edildi")
	}
	if _, err := h(context.Background(), "language.set", json.RawMessage(`{"language":"en"}`)); err != nil {
		t.Fatal(err)
	}
	var texts []string
	for _, k := range []string{"soon", "over", "granted", "denied", "break", "breakSoon", "eyes"} {
		for _, n := range []balanceNotice{{}, {App: "Chess"}, {Hours: true}, {In: 30}, {In: 30, App: "Chess"}} {
			n.Kind, n.Left, n.Action = k, 600, "dim"
			title, body, _ := n.text()
			texts = append(texts, title, body)
		}
	}
	for _, v := range []ShadeView{{Minutes: 90}, {Minutes: 60, App: "Chess", Ask: "denied"}, {Hours: true, Until: "tomorrow 09:00", Ask: "pending"}, {Paused: true},
		{Break: true, Until: "10:00"}, {Homework: true, App: "Chess", Until: "10:00"}, {Blocked: true, App: "Chess"}, {Blocked: true, App: "Chess", Ask: "closed"},
		{Minutes: 5, Password: "windows"}, {Minutes: 5, Password: "windows", Account: `PC\Ann`}, {Minutes: 5, Password: "parent"}} {
		texts = append(texts, v.title(), v.body(), v.ask())
	}
	p := newShadePad()
	for _, s := range []string{"wrong", "wait", "blank", "error"} {
		p.state, p.left, p.until = s, 3, time.Now().Add(time.Minute)
		texts = append(texts, p.view(time.Now()).hint)
	}
	for _, q := range callQuestions("Phone", []string{"pcMic", "adminMic", "pcCam", "adminCam"}) {
		texts = append(texts, q.body)
	}
	texts = append(texts, messageNotice("", 1, true), messageNotice("hi", 3, false))
	for _, s := range texts {
		if s == "" || strings.ContainsAny(s, "çğıöşüÇĞİÖŞÜ") || strings.Contains(s, "%!") {
			t.Errorf("İngilizce yazı: %q", s)
		}
	}
	title, body, _ := balanceNotice{Kind: "soon", Left: 600, Action: "dim", App: "Chess"}.text()
	if title != "Time is running out" || body != "10 min left of today's “Chess” time. When time is up and this app is in front, the screen goes black; save your work." {
		t.Errorf("uyarı: %q", body)
	}
}

// TestShadeLanguage: dil karartma isteğiyle de gelir; ekran kararmışken değişebilir.
func TestShadeLanguage(t *testing.T) {
	t.Cleanup(func() { lang.Set(lang.Turkish) })
	ops := &fakeShade{}
	h := ShadeHandler(ops, slog.New(slog.NewTextHandler(io.Discard, nil)))
	for _, l := range []string{"en", "tr"} {
		if _, err := h(context.Background(), "shade.show", json.RawMessage(`{"minutes":30,"lang":"`+l+`"}`)); err != nil {
			t.Fatal(err)
		}
		if lang.Code() != l {
			t.Fatalf("dil %s olmadı", l)
		}
	}
}
