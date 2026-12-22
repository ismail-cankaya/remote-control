package helper

import (
	"context"
	"encoding/json"
	"log/slog"
	"math"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// pointerIdle boyunca hareket gelmezse işaretçi gizlenir (kumanda kopmuş olabilir).
const pointerIdle = 2 * time.Second

// PointerOps, sunum işaretçisini çizer. x ve y sunumun göründüğü ekranda 0–1 arasıdır.
type PointerOps interface {
	ShowPointer(x, y float64) error
	HidePointer() error
}

// WithPointer `pointer.*` metotlarını işler, diğerlerini next'e bırakır.
func WithPointer(ops PointerOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	p := &pointer{ops: ops, log: log, idle: pointerIdle}
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch method {
		case "pointer.move":
			var v struct{ X, Y *float64 }
			if json.Unmarshal(params, &v) != nil || v.X == nil || v.Y == nil {
				return nil, invalid("x ve y gerekli")
			}
			if err := p.move(clamp01(*v.X), clamp01(*v.Y)); err != nil {
				log.Warn("işaretçi gösterilemedi", "err", err)
				return nil, unavailable("İşaretçi gösterilemedi")
			}
			return struct{}{}, nil
		case "pointer.hide":
			p.hide()
			return struct{}{}, nil
		}
		return next(ctx, method, params)
	}
}

func clamp01(v float64) float64 { return math.Min(1, math.Max(0, v)) }

type pointer struct {
	ops  PointerOps
	log  *slog.Logger
	idle time.Duration

	mu      sync.Mutex
	visible bool
	timer   *time.Timer
}

func (p *pointer) move(x, y float64) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if err := p.ops.ShowPointer(x, y); err != nil {
		return err
	}
	p.visible = true
	if p.timer == nil {
		p.timer = time.AfterFunc(p.idle, p.hide)
	} else {
		p.timer.Reset(p.idle)
	}
	return nil
}

func (p *pointer) hide() {
	p.mu.Lock()
	defer p.mu.Unlock()
	if !p.visible {
		return
	}
	p.visible = false
	if err := p.ops.HidePointer(); err != nil {
		p.log.Warn("işaretçi gizlenemedi", "err", err)
	}
}
