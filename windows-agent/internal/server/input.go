package server

import (
	"context"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

// sendInput fare ve klavye olaylarını yardımcıya iletir (ADR-0056). Günlüğe bağlantı başına
// bir kez yazılır; ne yazıldığı hiçbir yere yazılmaz.
func (c *conn) sendInput(msg protocol.Message) (any, *rpcError) {
	if c.s.prompting() { // kumanda kendi isteğini onaylayamasın
		return nil, unavailableReason("Bilgisayarda onay sorusu açık", "prompting")
	}
	c.mu.Lock()
	first := !c.inputUsed
	c.inputUsed = true
	c.mu.Unlock()
	if first {
		c.s.d.Log.Info("fare ve klavye kullanılıyor", "by", c.requesterName())
	}
	res, err := c.helperCall(c.ctx, msg.Method, msg.Params)
	if c.ctx.Err() != nil { // istek sürerken bağlantı kapandı
		c.releaseInput()
	}
	return res, err
}

// releaseInput kapanan bağlantının basılı bıraktıklarını kaldırır.
func (c *conn) releaseInput() {
	c.mu.Lock()
	used := c.inputUsed
	c.mu.Unlock()
	h := c.s.helper()
	if !used || h == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_, _ = h.Call(ctx, "input.send", map[string]any{"events": []map[string]string{{"t": "releaseAll"}}})
}
