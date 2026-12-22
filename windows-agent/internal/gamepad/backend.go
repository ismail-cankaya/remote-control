package gamepad

import (
	"context"
	"errors"
)

var (
	// ErrDriverMissing: PC'de sanal kol sürücüsü kurulu değil.
	ErrDriverMissing = errors.New("gamepad: sürücü yok")
	// ErrExposed: VIIPER sunucusu yalnız bu bilgisayarı değil ağı da dinliyor (ADR-0040 §6).
	ErrExposed = errors.New("gamepad: VIIPER sunucusu ağa açık")
)

// Backend, sanal Xbox 360 kolu ekleyebilen bir sürücü katmanıdır (ADR-0040 §5).
type Backend interface {
	Name() string // "viiper" | "vigem"
	// Probe, kol açılabilir mi: nil hazır, ErrDriverMissing kurulu değil, diğerleri arıza.
	Probe(ctx context.Context) error
	Open(ctx context.Context) (Pad, error)
}

// Pad, PC'ye takılmış sanal koldur. Submit tek goroutine'den çağrılır.
type Pad interface {
	Submit(Report) error
	// Player, XInput oyuncu numarası (1-4); bilinmiyorsa 0.
	Player() int
	// Rumble titreşim isteklerini verir; kol kapanınca kapanır.
	Rumble() <-chan Rumble
	// Close kolu PC'den çıkarır; birden çok kez çağrılabilir.
	Close() error
}

// offerRumble en yeni isteği bırakır; okunmamış eskisi düşer. Tek yazar içindir.
func offerRumble(ch chan Rumble, r Rumble) {
	for {
		select {
		case ch <- r:
			return
		default:
		}
		select {
		case <-ch:
		default:
		}
	}
}
