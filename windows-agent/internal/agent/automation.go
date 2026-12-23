package agent

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/alerts"
	"remotecontrol/windows-agent/internal/automation"
	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/session"
	"remotecontrol/windows-agent/internal/store"
	"remotecontrol/windows-agent/internal/sysinfo"
)

const shutdownDelay = 2 * time.Minute

type helperSource interface{ Helper() session.Helper }

// openAutomations kural motorunu bu bilgisayarın eylemlerine bağlar.
func openAutomations(dir string, near func(string) bool, st *store.PairedStore, hs helperSource, pw *power.Controller, al *alerts.Hub, log *slog.Logger) (*automation.Engine, error) {
	return automation.Open(automation.Options{
		Path:  filepath.Join(dir, "automations.json"),
		Probe: automation.ProbeARP,
		Do: func(ctx context.Context, action string) error {
			return runAutomation(ctx, action, hs, pw)
		},
		Known: func(id string) bool {
			return slices.ContainsFunc(st.List(), func(d store.Device) bool { return d.ClientID == id })
		},
		Near: near,
		Battery: func() (int, bool, bool) {
			b := sysinfo.Power()
			if b == nil {
				return 0, false, false
			}
			return b.Percent, b.OnAC, true
		},
		Ran: func(x automation.Entry) { al.RuleRan(x.Action, x.Error != "") },
		Log: log,
	})
}

func runAutomation(ctx context.Context, action string, hs helperSource, pw *power.Controller) error {
	helper := func(method string, params any) error {
		h := hs.Helper()
		if h == nil {
			return automation.ErrNoSession
		}
		_, err := h.Call(ctx, method, params)
		return err
	}
	switch action {
	case automation.ActionLock:
		return helper("session.lock", nil)
	case automation.ActionSleep:
		return pw.Suspend(false)
	case automation.ActionShutdown:
		// Süre, başında oturan kişi iptal edebilsin diyedir; açık belge varsa Windows yine sorar.
		_, err := pw.Schedule(power.ActionShutdown, shutdownDelay, false, "Otomasyon")
		return err
	case automation.ActionMute, automation.ActionUnmute:
		return helper("audio.mute", map[string]bool{"muted": action == automation.ActionMute})
	}
	return errors.New("bilinmeyen eylem")
}

// contacting, uyarı yoklayan telefonun adresini motora bildirir (uygulama kapalıyken de öğrenilir).
func contacting(next http.Handler, st *store.PairedStore, e *automation.Engine) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if tok, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer "); ok && tok != "" {
			if d, ok := st.FindByToken(tok); ok {
				e.Contact(d.ClientID, r.RemoteAddr)
			}
		}
		next.ServeHTTP(w, r)
	})
}
