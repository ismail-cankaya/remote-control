package helper

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// ShadeView, karartılan ekranda yazandır (ADR-0069).
type ShadeView struct {
	App     string `json:"app"` // boş: bilgisayarın tamamı
	Minutes int    `json:"minutes"`
}

func (v ShadeView) title() string {
	if v.App != "" {
		return "“" + cleanApp(v.App) + "” için bugünkü süre doldu"
	}
	return "Bugünkü bilgisayar süresi doldu"
}

func (v ShadeView) body() string {
	s := "Günlük sınır: " + spell(v.Minutes) + ". Yeni süre gece yarısı başlar."
	if v.App != "" {
		return s + "\nÖteki uygulamaları kullanabilirsiniz."
	}
	return s + "\nAçık programlarınız kapanmadı."
}

func spell(minutes int) string {
	h, m := minutes/60, minutes%60
	switch {
	case h == 0:
		return fmt.Sprintf("%d dakika", m)
	case m == 0:
		return fmt.Sprintf("%d saat", h)
	}
	return fmt.Sprintf("%d saat %d dakika", h, m)
}

// ShadeOps, karartma penceresidir.
type ShadeOps interface {
	Show(ShadeView) error
	Hide()
	// Front öndeki uygulamadır; uygulama listesi olmadan tanınır.
	Front() (FrontApp, bool)
}

// ShadeHandler `rc-session --shade` sürecinin isteklerini işler.
func ShadeHandler(ops ShadeOps, log *slog.Logger) ipc.Handler {
	return func(_ context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch method {
		case "shade.show":
			var v ShadeView
			if json.Unmarshal(params, &v) != nil || v.Minutes < 1 {
				return nil, invalid("karartma geçersiz")
			}
			if err := ops.Show(v); err != nil {
				log.Error("ekran karartılamadı", "err", err)
				return nil, unavailable("Ekran karartılamadı")
			}
			return struct{}{}, nil
		case "shade.hide":
			ops.Hide()
			return struct{}{}, nil
		case "shade.front":
			if a, ok := ops.Front(); ok {
				return map[string]any{"app": a}, nil
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "bilinmeyen metot: " + method}
	}
}
