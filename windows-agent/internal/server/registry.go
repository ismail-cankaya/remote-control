package server

import (
	"sync"

	"github.com/coder/websocket"
)

// registry, eşleşmiş bağlantıları clientId'ye göre tutar (iptalde kapatmak için).
type registry struct {
	mu    sync.Mutex
	conns map[string]map[*websocket.Conn]struct{}
}

func newRegistry() *registry {
	return &registry{conns: map[string]map[*websocket.Conn]struct{}{}}
}

func (r *registry) add(clientID string, c *websocket.Conn) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.conns[clientID] == nil {
		r.conns[clientID] = map[*websocket.Conn]struct{}{}
	}
	r.conns[clientID][c] = struct{}{}
}

func (r *registry) remove(clientID string, c *websocket.Conn) {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.conns[clientID], c)
	if len(r.conns[clientID]) == 0 {
		delete(r.conns, clientID)
	}
}

func (r *registry) closeClient(clientID string) {
	r.mu.Lock()
	conns := r.conns[clientID]
	delete(r.conns, clientID)
	r.mu.Unlock()
	for c := range conns {
		c.Close(websocket.StatusPolicyViolation, "eşleştirme iptal edildi")
	}
}
