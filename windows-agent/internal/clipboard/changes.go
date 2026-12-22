package clipboard

import (
	"context"
	"sync"
)

// Change, panonun kaçıncı değişikliği olduğudur. İçerik taşımaz.
type Change struct {
	ID uint64
	// Local: metni bu bilgisayarda biri kopyaladı. false: Remote Control'ün yazdığı metin ya da
	// metin olmayan içerik; bunlar başka cihaza haber verilmez (döngü olmaz).
	Local bool
}

// Changes son değişikliği tutar ve bekleyenlere haber verir.
type Changes struct {
	mu   sync.Mutex
	cur  Change
	next chan struct{} // sonraki değişiklikte kapanır
}

// NewChanges, hiç değişiklik görülmemiş durumdur (ID 0).
func NewChanges() *Changes { return &Changes{next: make(chan struct{})} }

// Mark yeni bir değişikliği bildirir.
func (c *Changes) Mark(local bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.cur = Change{ID: c.cur.ID + 1, Local: local}
	close(c.next)
	c.next = make(chan struct{})
}

// Wait, son değişiklik after'dan farklıysa onu hemen, değilse gelince döner. ctx biterse
// değişiklik yok demektir: ID after'dır.
func (c *Changes) Wait(ctx context.Context, after uint64) Change {
	for {
		c.mu.Lock()
		cur, next := c.cur, c.next
		c.mu.Unlock()
		if cur.ID != after {
			return cur
		}
		select {
		case <-next:
		case <-ctx.Done():
			return Change{ID: after}
		}
	}
}
