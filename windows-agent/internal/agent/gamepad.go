package agent

import (
	"context"
	"encoding/json"
	"log/slog"
	"time"

	"remotecontrol/windows-agent/internal/gamepad"
	"remotecontrol/windows-agent/internal/session"
)

// newGamepadManager oyun kolu yöneticisini kurar: önce VIIPER, yoksa ViGEmBus (ADR-0040 §5).
func newGamepadManager(sess *session.Manager, log *slog.Logger, blocked func() bool) *gamepad.Manager {
	viiper := &gamepad.Viiper{Ensure: func(ctx context.Context) (gamepad.ViiperServer, error) {
		h := sess.Helper()
		if h == nil {
			return gamepad.ViiperServer{}, gamepad.ErrNoSession
		}
		ctx, cancel := context.WithTimeout(ctx, 8*time.Second) // VIIPER'ın açılması ≤ 5 sn
		defer cancel()
		raw, err := h.Call(ctx, "gamepad.viiper", struct{}{})
		if err != nil {
			return gamepad.ViiperServer{}, err
		}
		var r struct {
			Installed bool `json:"installed"`
			gamepad.ViiperServer
		}
		if err := json.Unmarshal(raw, &r); err != nil {
			return gamepad.ViiperServer{}, err
		}
		if !r.Installed {
			return gamepad.ViiperServer{}, gamepad.ErrDriverMissing
		}
		return r.ViiperServer, nil
	}}
	return gamepad.NewManager(gamepad.Deps{Backends: []gamepad.Backend{viiper, gamepad.ViGEm{}}, Log: log, Blocked: blocked})
}
