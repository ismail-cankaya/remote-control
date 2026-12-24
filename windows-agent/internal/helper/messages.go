package helper

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// MessageOps, okunmamış mesaj bildirimleridir (ADR-0066). Kumanda başına tek bildirim durur;
// tıklanınca masaüstü uygulaması o konuşmayı açar.
type MessageOps interface {
	Notify(clientID, name, text string) error
	Clear(clientID string)
	// Locked: oturum kilitli ya da durumu bilinmiyor; metin gösterilmez.
	Locked() bool
}

// messageNotice bildirimin metnidir.
func messageNotice(text string, count int, locked bool) string {
	head := lang.T("Yeni mesaj", "New message")
	if count > 1 {
		head = fmt.Sprintf(lang.T("%d yeni mesaj", "%d new messages"), count)
	}
	switch {
	case locked || text == "":
		return head
	case count > 1:
		return head + ": " + text
	}
	return text
}

// WithMessages, message.notify ve message.clear isteklerini işler; kalanını next'e verir.
func WithMessages(ops MessageOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if method != "message.notify" && method != "message.clear" {
			return next(ctx, method, params)
		}
		var p struct {
			ClientID string `json:"clientId"`
			Name     string `json:"name"`
			Text     string `json:"text"`
			Count    int    `json:"count"`
		}
		if json.Unmarshal(params, &p) != nil || p.ClientID == "" {
			return nil, invalid("clientId gerekli")
		}
		if method == "message.clear" {
			ops.Clear(p.ClientID)
			return struct{}{}, nil
		}
		if err := ops.Notify(p.ClientID, p.Name, messageNotice(p.Text, p.Count, ops.Locked())); err != nil {
			log.Warn("mesaj bildirimi gösterilemedi", "err", err)
			return nil, unavailable("Bildirim gösterilemedi")
		}
		return struct{}{}, nil
	}
}
