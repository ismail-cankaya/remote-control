package server

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/protocol"
)

// wire, bir WebSocket bağlantısına eşzamanlı güvenli protokol mesajı yazar.
type wire struct {
	ws  *websocket.Conn
	ctx context.Context
	log *slog.Logger
	mu  sync.Mutex
}

func (w *wire) write(m protocol.Message) {
	b, err := protocol.Encode(m)
	if err != nil {
		w.log.Error("mesaj kodlanamadı", "err", err)
		return
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	_ = w.ws.Write(w.ctx, websocket.MessageText, b)
}

func (w *wire) sendResult(id int64, v any) {
	b, err := json.Marshal(v)
	if err != nil {
		w.sendError(id, newErr(protocol.CodeInternal, "yanıt kodlanamadı"))
		return
	}
	w.write(protocol.Message{Kind: protocol.KindResponse, ID: id, Result: b})
}

func (w *wire) sendError(id int64, e *rpcError) {
	pe := &protocol.Error{Code: e.code, Message: e.message}
	if e.data != nil {
		pe.Data, _ = json.Marshal(e.data)
	}
	w.write(protocol.Message{Kind: protocol.KindError, ID: id, Error: pe})
}

func (w *wire) sendEvent(name string, data any) {
	b, err := json.Marshal(data)
	if err != nil {
		return
	}
	w.write(protocol.Message{Kind: protocol.KindEvent, Event: name, Data: b})
}

func (w *wire) reply(id int64, v any, e *rpcError) {
	if e != nil {
		w.sendError(id, e)
		return
	}
	w.sendResult(id, v)
}
