package helper

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/winlist"
)

const (
	maxIconIDs = 24
	// maxIconBytes, tek yanıttaki simgelerin base64 toplamıdır.
	maxIconBytes = 512 << 10
	// iconBudget, simgelere ayrılan süredir; servis çağrısı 5 sn'de düşer.
	iconBudget  = 3 * time.Second
	maxWindowID = 64
)

var (
	// ErrAppUnknown: kimlik listede yok.
	ErrAppUnknown = errors.New("uygulama listede yok")
	// ErrAppsNotReady: ilk tarama henüz bitmedi.
	ErrAppsNotReady = errors.New("uygulama listesi hazır değil")
)

// AppOps, uygulama ve pencere işlemleridir (ADR-0037).
type AppOps interface {
	Apps(refresh bool) (list []apps.App, ready bool)
	// Icon PNG döner; simge yoksa nil. ctx bitince hata döner.
	Icon(ctx context.Context, id string) ([]byte, error)
	Launch(id string) error
	Windows() ([]winlist.Window, error)
	ActivateWindow(id string) error
	CloseWindow(id string) error
}

// WithApps `app.*` ve `window.*` metotlarını işler, diğerlerini next'e bırakır. Günlüğe açılan
// uygulamanın kimliği yazılır; pencere başlığı yazılmaz.
func WithApps(ops AppOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if !strings.HasPrefix(method, "app.") && !strings.HasPrefix(method, "window.") {
			return next(ctx, method, params)
		}
		m, perr := fields(params)
		if perr != nil {
			return nil, perr
		}
		switch method {
		case "app.list":
			refresh, perr := boolField(m, "refresh", false)
			if perr != nil {
				return nil, perr
			}
			list, ready := ops.Apps(refresh)
			if list == nil {
				list = []apps.App{}
			}
			return map[string]any{"ready": ready, "apps": list}, nil
		case "app.icons":
			return appIcons(ctx, ops, m)
		case "app.launch":
			id, perr := idField(m, apps.MaxIDLen)
			if perr != nil {
				return nil, perr
			}
			err := ops.Launch(id)
			switch {
			case err == nil:
				log.Info("uygulama açıldı", "app", id)
				return struct{}{}, nil
			case errors.Is(err, ErrAppUnknown):
				return nil, invalid("Uygulama listede yok; listeyi yenileyin")
			case errors.Is(err, ErrAppsNotReady):
				return nil, unavailable("Uygulama listesi hazırlanıyor")
			}
			log.Warn("uygulama açılamadı", "app", id, "err", err)
			if errors.Is(err, apps.ErrDenied) {
				return nil, &protocol.Error{Code: protocol.CodePermissionDenied, Message: "Windows uygulamanın açılmasına izin vermedi"}
			}
			return nil, unavailable("Uygulama açılamadı")
		case "window.list":
			list, err := ops.Windows()
			if err != nil {
				log.Warn("pencereler listelenemedi", "err", err)
				return nil, unavailable("Pencereler listelenemedi")
			}
			return map[string]any{"windows": list}, nil
		case "window.activate", "window.close":
			id, perr := idField(m, maxWindowID)
			if perr != nil {
				return nil, perr
			}
			do := ops.ActivateWindow
			if method == "window.close" {
				do = ops.CloseWindow
			}
			if err := do(id); err != nil {
				log.Info("pencere işlemi olmadı", "method", method, "err", err)
				return nil, windowErr(err)
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "Bilinmeyen metot: " + method}
	}
}

func windowErr(err error) *protocol.Error {
	switch {
	case errors.Is(err, winlist.ErrNotFound):
		return invalid("Pencere artık açık değil")
	case errors.Is(err, winlist.ErrElevated):
		return &protocol.Error{Code: protocol.CodePermissionDenied, Message: "Yönetici olarak çalışan pencereye işlem yapılamaz",
			Data: json.RawMessage(`{"reason":"elevated_window"}`)}
	case errors.Is(err, winlist.ErrNotForeground):
		return &protocol.Error{Code: protocol.CodeUnavailable, Message: "Windows pencereyi öne getirmedi",
			Data: json.RawMessage(`{"reason":"not_foreground"}`)}
	}
	return unavailable("Pencere işlemi yapılamadı")
}

func idField(m map[string]json.RawMessage, maxLen int) (string, *protocol.Error) {
	var id string
	if raw, ok := m["id"]; !ok || json.Unmarshal(raw, &id) != nil || id == "" || len(id) > maxLen {
		return "", invalid("id gerekli")
	}
	return id, nil
}

// appIcons istenen simgeleri sırayla toplar. Süre ya da boyut yetmezse kalan kimlikler
// yanıta yazılmaz (kumanda yeniden ister).
func appIcons(ctx context.Context, ops AppOps, m map[string]json.RawMessage) (any, *protocol.Error) {
	var ids []string
	if raw, ok := m["ids"]; !ok || json.Unmarshal(raw, &ids) != nil {
		return nil, invalid("ids dize dizisi olmalı")
	}
	if len(ids) == 0 || len(ids) > maxIconIDs {
		return nil, invalid("ids 1-24 kimlik içermeli")
	}
	for _, id := range ids {
		if id == "" || len(id) > apps.MaxIDLen {
			return nil, invalid("Geçersiz kimlik")
		}
	}
	ctx, cancel := context.WithTimeout(ctx, iconBudget)
	defer cancel()
	icons := map[string]*string{}
	size := 0
	for _, id := range ids {
		b, err := ops.Icon(ctx, id)
		if ctx.Err() != nil {
			break
		}
		if errors.Is(err, ErrAppsNotReady) {
			continue // sonra yeniden istenebilir
		}
		if err != nil || len(b) == 0 {
			icons[id] = nil
			continue
		}
		s := base64.StdEncoding.EncodeToString(b)
		if size += len(s); size > maxIconBytes {
			break
		}
		icons[id] = &s
	}
	return map[string]any{"icons": icons}, nil
}
