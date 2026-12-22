package helper

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"time"
	"unicode/utf8"

	"remotecontrol/windows-agent/internal/clipboard"
	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// ClipboardOps, pano işlemleridir (ADR-0038); clipboard.Manager.
type ClipboardOps interface {
	Get(allowSensitive bool) (clipboard.Content, error)
	Set(text string, sensitive bool) error
	GetImage() (clipboard.Image, error)
	SetImage(image []byte) error
}

// clipboardWait, değişiklik yoksa `clipboard.wait`in yanıtlanacağı süredir; servis yeniden sorar.
const clipboardWait = 30 * time.Second

// WithClipboard `clipboard.*` metotlarını işler, diğerlerini next'e bırakır. Metin günlüğe
// yazılmaz. changes, `clipboard.wait`in beklediği değişikliklerdir (içerik taşımaz).
func WithClipboard(ops ClipboardOps, changes *clipboard.Changes, log *slog.Logger, next ipc.Handler) ipc.Handler {
	images := &imageReader{ops: ops, changes: changes}
	incoming := &imageWriter{ops: ops}
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if !strings.HasPrefix(method, "clipboard.") {
			return next(ctx, method, params)
		}
		m, perr := fields(params)
		if perr != nil {
			return nil, perr
		}
		switch method {
		case "clipboard.get":
			allow, perr := boolField(m, "allowSensitive", false)
			if perr != nil {
				return nil, perr
			}
			c, err := ops.Get(allow)
			switch {
			case err != nil:
				return nil, clipboardErr(log, method, err)
			case c.Text != "":
				return map[string]any{"text": c.Text, "sensitive": c.Sensitive}, nil
			case c.Sensitive:
				return map[string]any{"sensitive": true}, nil
			}
			return map[string]any{"empty": true}, nil
		case "clipboard.image":
			return images.read(log, params)
		case "clipboard.setImage":
			return incoming.write(log, params)
		case "clipboard.wait":
			var after uint64
			if raw, ok := m["after"]; ok && json.Unmarshal(raw, &after) != nil {
				return nil, invalid("after sayı olmalı")
			}
			wctx, cancel := context.WithTimeout(ctx, clipboardWait)
			defer cancel()
			c := changes.Wait(wctx, after)
			return map[string]any{"id": c.ID, "local": c.Local, "image": c.Image}, nil
		case "clipboard.set":
			var text string
			if raw, ok := m["text"]; !ok || json.Unmarshal(raw, &text) != nil || text == "" {
				return nil, invalid("text gerekli")
			}
			if len(text) > clipboard.MaxBytes || !utf8.ValidString(text) || strings.ContainsRune(text, 0) {
				return nil, invalid("text en çok 128 KiB olmalı ve NUL içermemeli")
			}
			sensitive, perr := boolField(m, "sensitive", false)
			if perr != nil {
				return nil, perr
			}
			if err := ops.Set(text, sensitive); err != nil {
				return nil, clipboardErr(log, method, err)
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "Bilinmeyen metot: " + method}
	}
}

func clipboardErr(log *slog.Logger, method string, err error) *protocol.Error {
	log.Info("pano işlemi olmadı", "method", method, "err", err)
	e := unavailable("Panoya erişilemedi")
	switch {
	case errors.Is(err, clipboard.ErrBusy):
		e.Message, e.Data = "Pano başka bir programda açık; yeniden deneyin", json.RawMessage(`{"reason":"busy"}`)
	case errors.Is(err, clipboard.ErrUnsupported):
		e.Message, e.Data = "Görselin türü desteklenmiyor", json.RawMessage(`{"reason":"unsupported"}`)
	case errors.Is(err, clipboard.ErrTooLarge) && method != "clipboard.get":
		e.Message, e.Data = "Görsel çok büyük (en çok 16 MB)", json.RawMessage(`{"reason":"too_large"}`)
	case errors.Is(err, clipboard.ErrTooLarge):
		e.Message, e.Data = "Panodaki metin çok uzun (en çok 128 KB)", json.RawMessage(`{"reason":"too_large"}`)
	}
	return e
}
