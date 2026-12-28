package helper

import (
	"context"
	"encoding/json"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// TestEnglishTexts, görüşme ve mesaj yazılarının İngilizcede Türkçe harf ya da biçim artığı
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
	for _, q := range callQuestions("Phone", []string{"pcMic", "adminMic", "pcCam", "adminCam"}) {
		texts = append(texts, q.body)
	}
	texts = append(texts, messageNotice("", 1, true), messageNotice("hi", 3, false))
	for _, s := range texts {
		if s == "" || strings.ContainsAny(s, "çğıöşüÇĞİÖŞÜ") || strings.Contains(s, "%!") {
			t.Errorf("İngilizce yazı: %q", s)
		}
	}
}
