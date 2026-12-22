package helper

import (
	"encoding/json"
	"log/slog"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/clipboard"
	"remotecontrol/windows-agent/internal/protocol"
)

const (
	// imageChunk, base64 ile 1 MiB mesaja sığar.
	imageChunk = 512 << 10
	// imageKeep: son parçası istenmeyen görselin bellekte kaldığı süre.
	imageKeep = time.Minute
)

// imageReader panodaki görseli parça parça verir (ADR-0053). Görsel bir kez okunur: aynı
// kopyalamayı isteyen cihazlar aynı baytları alır.
type imageReader struct {
	ops     ClipboardOps
	changes *clipboard.Changes

	mu   sync.Mutex
	id   uint64
	png  []byte
	drop *time.Timer
}

// read: offset 0 yeni kopyalamayı okur, sonrakiler id ile aynı görselin devamını ister.
func (r *imageReader) read(log *slog.Logger, params json.RawMessage) (any, *protocol.Error) {
	var p struct {
		ID     uint64 `json:"id"`
		Offset int    `json:"offset"`
	}
	if len(params) > 0 && json.Unmarshal(params, &p) != nil || p.Offset < 0 {
		return nil, invalid("id ve offset sayı olmalı")
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if p.Offset == 0 {
		if now := r.changes.Current().ID; r.png == nil || r.id != now {
			r.png = nil
			img, err := r.ops.GetImage()
			switch {
			case err != nil:
				return nil, clipboardErr(log, "clipboard.image", err)
			case img.Sensitive:
				return map[string]any{"sensitive": true}, nil
			case len(img.PNG) == 0:
				return map[string]any{"empty": true}, nil
			}
			r.id, r.png = now, img.PNG
		}
	} else if r.png == nil || p.ID != r.id || p.Offset >= len(r.png) {
		return nil, &protocol.Error{
			Code: protocol.CodeConflict, Message: "Panodaki görsel değişti", Data: json.RawMessage(`{"reason":"changed"}`),
		}
	}
	if r.drop != nil {
		r.drop.Stop()
	}
	r.drop = time.AfterFunc(imageKeep, func() {
		r.mu.Lock()
		defer r.mu.Unlock()
		r.png = nil
	})
	end := min(p.Offset+imageChunk, len(r.png))
	return map[string]any{"id": r.id, "size": len(r.png), "data": r.png[p.Offset:end]}, nil // []byte → base64
}
