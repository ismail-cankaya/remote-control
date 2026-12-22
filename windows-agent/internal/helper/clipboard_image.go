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

// imageWriter gelen parçaları birleştirir, son parçada panoya yazar. Aynı anda tek aktarım
// tutulur.
type imageWriter struct {
	ops ClipboardOps

	mu   sync.Mutex
	id   string
	size int
	buf  []byte
	drop *time.Timer
}

func (w *imageWriter) write(log *slog.Logger, params json.RawMessage) (any, *protocol.Error) {
	var p struct {
		ID     string `json:"id"`
		Offset int    `json:"offset"`
		Size   int    `json:"size"`
		Data   []byte `json:"data"` // base64
	}
	if json.Unmarshal(params, &p) != nil || p.ID == "" || p.Offset < 0 || p.Size < 1 || p.Size > clipboard.MaxImageBytes || len(p.Data) == 0 {
		return nil, invalid("id, offset, size (en çok 16 MiB) ve data gerekli")
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	if p.Offset == 0 {
		w.id, w.size, w.buf = p.ID, p.Size, make([]byte, 0, p.Size)
	}
	if w.buf == nil || p.ID != w.id || p.Size != w.size || p.Offset != len(w.buf) || p.Offset+len(p.Data) > w.size {
		return nil, invalid("parça sırası bozuk")
	}
	w.buf = append(w.buf, p.Data...)
	if w.drop != nil {
		w.drop.Stop()
	}
	if len(w.buf) < w.size {
		w.drop = time.AfterFunc(imageKeep, func() {
			w.mu.Lock()
			defer w.mu.Unlock()
			w.buf = nil
		})
		return struct{}{}, nil
	}
	image := w.buf
	w.buf = nil
	if err := w.ops.SetImage(image); err != nil {
		return nil, clipboardErr(log, "clipboard.setImage", err)
	}
	return struct{}{}, nil
}
