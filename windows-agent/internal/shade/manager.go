// Package shade, süresi dolan oturumun ekranını karartan SYSTEM yetkili süreci yönetir
// (ADR-0069). Süreç yalnız gerektiğinde açılır; standart kullanıcı onu kapatamaz.
package shade

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"
	"time"
)

// IdleStop: işi biten süreç bu kadar sonra kapanır.
const IdleStop = time.Minute

// Conn, sürecin borusudur (ipc.Conn uyar).
type Conn interface {
	Call(ctx context.Context, method string, params any) (json.RawMessage, error)
	Close() error
	Done() <-chan struct{}
}

// Launched, bağlanmış bir süreçtir.
type Launched struct {
	Conn Conn
	Kill func() error
}

// Launch süreci oturumda başlatır ve bağlanmasını bekler.
type Launch func(ctx context.Context, session uint32) (*Launched, error)

// Manager her oturum için en çok bir süreç tutar.
type Manager struct {
	launch Launch
	log    *slog.Logger
	idle   time.Duration

	mu    sync.Mutex
	procs map[uint32]*proc
}

type proc struct {
	*Launched
	stop *time.Timer
}

// New bir yönetici kurar.
func New(launch Launch, log *slog.Logger) *Manager {
	return &Manager{launch: launch, log: log, idle: IdleStop, procs: map[uint32]*proc{}}
}

// Call isteği oturumun sürecine iletir; süreç yoksa ya da kapandıysa bir kez başlatır.
func (m *Manager) Call(ctx context.Context, session uint32, method string, params any) (json.RawMessage, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for try := 0; ; try++ {
		p := m.procs[session]
		fresh := p == nil
		if fresh {
			l, err := m.launch(ctx, session)
			if err != nil {
				return nil, err
			}
			p = &proc{Launched: l}
			m.procs[session] = p
		}
		if p.stop != nil {
			p.stop.Stop()
		}
		res, err := p.Conn.Call(ctx, method, params)
		if err == nil {
			p.stop = time.AfterFunc(m.idle, func() { m.end(session, p) })
			return res, nil
		}
		m.drop(session, p)
		if fresh || try > 0 || ctx.Err() != nil {
			return nil, err
		}
		m.log.Warn("karartma süreci yanıt vermedi; yeniden başlatılıyor", "err", err)
	}
}

// Hide karartmayı kaldırır; süreç yoksa yapacak iş de yoktur.
func (m *Manager) Hide(ctx context.Context, session uint32) error {
	m.mu.Lock()
	p := m.procs[session]
	m.mu.Unlock()
	if p == nil {
		return nil
	}
	_, err := m.Call(ctx, session, "shade.hide", nil)
	if err != nil {
		m.end(session, p) // pencere süreçle birlikte kapanır
	}
	return err
}

func (m *Manager) end(session uint32, p *proc) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.drop(session, p)
}

// drop süreci kapatır. m.mu altında çağrılır.
func (m *Manager) drop(session uint32, p *proc) {
	if m.procs[session] != p {
		return
	}
	delete(m.procs, session)
	if p.stop != nil {
		p.stop.Stop()
	}
	_ = p.Conn.Close()
	_ = p.Kill()
}

// Close bütün süreçleri kapatır.
func (m *Manager) Close() {
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, p := range m.procs {
		m.drop(id, p)
	}
}
