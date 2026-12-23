package agent

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"slices"
	"testing"

	"remotecontrol/windows-agent/internal/automation"
	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/session"
)

type autoHelper struct{ calls []string }

func (h *autoHelper) Call(_ context.Context, m string, p any) (json.RawMessage, error) {
	b, _ := json.Marshal(p)
	h.calls = append(h.calls, m+" "+string(b))
	return nil, nil
}
func (*autoHelper) SessionID() uint32 { return 1 }
func (*autoHelper) UserName() string  { return "u" }

type helperOf struct{ h session.Helper }

func (o helperOf) Helper() session.Helper { return o.h }

func TestOtomasyonEylemleri(t *testing.T) {
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	pw := power.NewController(power.DryRunOS{Log: log}, nil, nil)
	h := &autoHelper{}
	for _, a := range []string{automation.ActionLock, automation.ActionMute, automation.ActionUnmute, automation.ActionSleep, automation.ActionShutdown} {
		if err := runAutomation(context.Background(), a, helperOf{h}, pw); err != nil {
			t.Errorf("%s: %v", a, err)
		}
	}
	if p := pw.State(); p == nil || p.Action != power.ActionShutdown {
		t.Fatalf("kapatma kurulmadı: %+v", p)
	}
	want := []string{"session.lock null", `audio.mute {"muted":true}`, `audio.mute {"muted":false}`}
	if !slices.Equal(h.calls, want) {
		t.Fatalf("çağrılar = %q", h.calls)
	}
	if err := runAutomation(context.Background(), automation.ActionLock, helperOf{}, pw); err == nil {
		t.Fatal("oturum yokken hata beklenirdi")
	}
	if err := runAutomation(context.Background(), "cmd", helperOf{h}, pw); err == nil {
		t.Fatal("bilinmeyen eylem")
	}
}
