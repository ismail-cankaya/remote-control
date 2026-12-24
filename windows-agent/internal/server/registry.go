package server

import "sync"

// registry, eşleşmiş bağlantıları clientId'ye göre tutar (iptalde kapatmak, olay yaymak için).
type registry struct {
	mu    sync.Mutex
	conns map[string]map[*conn]struct{}
}

func newRegistry() *registry {
	return &registry{conns: map[string]map[*conn]struct{}{}}
}

func (r *registry) add(clientID string, c *conn) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.conns[clientID] == nil {
		r.conns[clientID] = map[*conn]struct{}{}
	}
	r.conns[clientID][c] = struct{}{}
}

// each, tüm eşleşmiş bağlantılarda fn'i çağırır (kilit dışında).
func (r *registry) each(fn func(*conn)) {
	r.mu.Lock()
	var all []*conn
	for _, set := range r.conns {
		for c := range set {
			all = append(all, c)
		}
	}
	r.mu.Unlock()
	for _, c := range all {
		fn(c)
	}
}

func (r *registry) remove(clientID string, c *conn) {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.conns[clientID], c)
	if len(r.conns[clientID]) == 0 {
		delete(r.conns, clientID)
	}
}

// closeClient kumandanın bütün bağlantılarını hemen yetkisiz kılar, sonra kapatır; karşı tarafı
// beklemez. Dönen kanal hepsi kapanınca kapanır.
func (r *registry) closeClient(clientID string) <-chan struct{} {
	r.mu.Lock()
	conns := r.conns[clientID]
	delete(r.conns, clientID)
	r.mu.Unlock()
	for c := range conns {
		c.revoked.Store(true)
	}
	var wg sync.WaitGroup
	for c := range conns {
		wg.Go(c.closeRevoked)
	}
	done := make(chan struct{})
	go func() {
		wg.Wait()
		close(done)
	}()
	return done
}
