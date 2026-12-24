package helper

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"strings"
	"testing"
	"time"
)

type nullShade struct{ last ShadeView }

func (s *nullShade) Show(v ShadeView) (bool, error)                  { s.last = v; return false, nil }
func (s *nullShade) Hide()                                           {}
func (s *nullShade) Wait(_ context.Context, _ ShadeReply) ShadeInput { return ShadeInput{} }
func (s *nullShade) Front() (FrontApp, bool)                         { return FrontApp{}, false }

func TestBreakAndHomeworkTexts(t *testing.T) {
	s := &nullShade{}
	h := ShadeHandler(s, slog.New(slog.NewTextHandler(io.Discard, nil)))
	for raw, want := range map[string]string{
		`{"break":true,"ask":"closed","until":"15:20"}`:                                "15:20 olunca açılır",
		`{"blocked":true,"homework":true,"ask":"closed","app":"Oyun","until":"18:00"}`: "Bitiş: 18:00",
	} {
		if _, err := h(context.Background(), "shade.show", json.RawMessage(raw)); err != nil {
			t.Errorf("%s: %v", raw, err)
		} else if b := s.last.body(); !strings.Contains(b, want) {
			t.Errorf("%s: %q", raw, b)
		}
	}
	for kind, want := range map[string]string{"eyes": "uzak bir noktaya", "break": "10 dakika ara", "breakSoon": "60 saniye sonra ekran 10 dakikalığına"} {
		_, body, show := balanceNotice{Kind: kind, Left: 600, In: 60}.text()
		if !strings.Contains(body, want) || show < 10*time.Second {
			t.Errorf("%s: %q %v", kind, body, show)
		}
	}
}
