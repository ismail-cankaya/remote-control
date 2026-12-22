package gamepad

import (
	"context"
	"log/slog"
)

// NewFakeManager, sürücüsüz yöneticidir; yalnız rc-testagent --gamepad-fake içindir.
func NewFakeManager(log *slog.Logger) *Manager {
	return NewManager(Deps{Backends: []Backend{devBackend{}}, Log: log})
}

type devBackend struct{}

func (devBackend) Name() string                      { return "viiper" }
func (devBackend) Probe(context.Context) error       { return nil }
func (devBackend) Open(context.Context) (Pad, error) { return &devPad{r: make(chan Rumble, 1)}, nil }

// devPad: A basılıyken tetik değerleri kadar titreşim döner.
type devPad struct{ r chan Rumble }

func (p *devPad) Player() int           { return 1 }
func (p *devPad) Rumble() <-chan Rumble { return p.r }
func (p *devPad) Close() error          { return nil }
func (p *devPad) Submit(r Report) error {
	out := Rumble{}
	if r.Buttons&ButtonA != 0 {
		out = Rumble{Large: r.LT, Small: r.RT}
	}
	offerRumble(p.r, out)
	return nil
}
