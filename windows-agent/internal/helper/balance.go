package helper

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// BalanceOps, süre sınırının oturumdaki işleridir (ADR-0068).
type BalanceOps interface {
	// Idle, son tuş ya da fare hareketinden beri geçen süredir.
	Idle() time.Duration
	// Sound: şu an ses çalıyor.
	Sound() bool
	// ShowNotice uyarıyı odağı almadan gösterir; yenisi eskisinin yerine geçer.
	ShowNotice(title, body string, d time.Duration) error
}

type balanceNotice struct {
	Kind   string `json:"kind"`
	Left   int    `json:"leftSeconds"`
	Action string `json:"action"`
	In     int    `json:"inSeconds"`
}

// text uyarının metni ve görünme süresidir.
func (n balanceNotice) text() (title, body string, show time.Duration) {
	if n.Kind == "soon" {
		left := fmt.Sprintf("%d dakika", (n.Left+59)/60)
		if n.Left <= 60 {
			left = "1 dakikadan az"
		}
		body = "Bugünkü bilgisayar sürenizin bitmesine " + left + " kaldı."
		if n.Action == "lock" {
			body += " Süre dolunca ekran kilitlenir; işinizi kaydedin."
		}
		return "Süre azalıyor", body, 20 * time.Second
	}
	body = "Bugünkü bilgisayar süreniz doldu."
	if n.In > 0 {
		body += fmt.Sprintf(" Ekran %d saniye sonra kilitlenecek; işinizi kaydedin.", n.In)
		return "Süre doldu", body, time.Duration(n.In) * time.Second
	}
	return "Süre doldu", body, 30 * time.Second
}

// WithBalance, balance.activity ve balance.notice isteklerini işler; kalanını next'e verir.
func WithBalance(ops BalanceOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch method {
		case "balance.activity":
			return map[string]any{"idleSeconds": int(ops.Idle() / time.Second), "sound": ops.Sound()}, nil
		case "balance.notice":
			var n balanceNotice
			if json.Unmarshal(params, &n) != nil || n.Kind != "soon" && n.Kind != "over" || n.Left < 0 || n.In < 0 {
				return nil, invalid("uyarı geçersiz")
			}
			if err := ops.ShowNotice(n.text()); err != nil {
				log.Warn("süre uyarısı gösterilemedi", "err", err)
				return nil, unavailable("Uyarı gösterilemedi")
			}
			return struct{}{}, nil
		}
		return next(ctx, method, params)
	}
}
