package helper

import (
	"context"
	"encoding/json"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// WithLanguage, language.set isteğiyle bundan sonra açılan yazıların dilini değiştirir
// (ADR-0093); kalanını next'e verir.
func WithLanguage(next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if method != "language.set" {
			return next(ctx, method, params)
		}
		var p struct {
			Language string `json:"language"`
		}
		if json.Unmarshal(params, &p) != nil || !lang.Valid(p.Language) {
			return nil, invalid("language tr ya da en olmalı")
		}
		lang.Set(p.Language)
		return struct{}{}, nil
	}
}
