package helper

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// ErrNotInstalled: VIIPER bu kullanıcı için kurulu değil.
var ErrNotInstalled = errors.New("helper: VIIPER kurulu değil")

// ViiperLauncher, VIIPER sunucusunu gerekirse kullanıcının oturumunda başlatır ve yerel
// adreslerini döner (ADR-0040 §10). Program kullanıcının yazabildiği klasördedir; bu yüzden
// servis (SYSTEM) onu hiçbir zaman kendisi çalıştırmaz.
type ViiperLauncher interface {
	Ensure(ctx context.Context) (api, usb string, err error)
}

// WithGamepad, gamepad.viiper isteğini ekler; diğerlerini next'e bırakır.
func WithGamepad(l ViiperLauncher, log *slog.Logger, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if method != "gamepad.viiper" {
			return next(ctx, method, params)
		}
		api, usb, err := l.Ensure(ctx)
		switch {
		case errors.Is(err, ErrNotInstalled):
			return map[string]any{"installed": false}, nil
		case err != nil:
			log.Warn("VIIPER başlatılamadı", "err", err)
			return nil, unavailable("VIIPER başlatılamadı")
		}
		return map[string]any{"installed": true, "api": api, "usb": usb}, nil
	}
}
