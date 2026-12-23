package input

import (
	"errors"
	"fmt"
	"math"
	"strings"
	"sync"
)

// Monitor, yayınlanan monitörün sanal masaüstündeki yeridir (fiziksel piksel).
type Monitor struct{ X, Y, W, H int }

// Injector girişi PC'ye uygular (Windows: SendInput).
type Injector interface {
	Move(x, y int) error
	MoveBy(dx, dy int) error
	Button(b string, down bool) error
	Wheel(dx, dy int) error
	Key(vk, scan uint16, extended, down bool) error
	Text(s string) error
}

// Mapper olayları monitöre göre uygular ve basılı tuş/düğmeleri izler.
type Mapper struct {
	inj Injector
	mon func() Monitor

	// Allow verilirse ve olay için false dönerse olay uygulanmaz (yükseltilmiş pencere,
	// onaysız). Basılı tuş/düğmenin bırakılması ve ReleaseAll her zaman uygulanır.
	Allow func(Event) bool

	mu      sync.Mutex
	held    []string // basılış sırasıyla: "key:<code>" | "button:<b>"
	blocked bool

	lastX, lastY int // son move hedefi (sanal masaüstü pikseli; teşhis)
	hasLast      bool
}

// NewMapper eşleyici kurar.
func NewMapper(inj Injector, mon func() Monitor) *Mapper {
	return &Mapper{inj: inj, mon: mon}
}

// Blocked, son olayın Allow yüzünden uygulanmadığını söyler.
func (m *Mapper) Blocked() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.blocked
}

// LastTarget, son `move` olayının hedef pikselidir (teşhis); hareket yoksa ok false.
func (m *Mapper) LastTarget() (x, y int, ok bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.lastX, m.lastY, m.hasLast
}

func (m *Mapper) isHeld(id string) int {
	for i, h := range m.held {
		if h == id {
			return i
		}
	}
	return -1
}

// Apply olayı uygular.
func (m *Mapper) Apply(e Event) error {
	if e.Type == TypeReleaseAll {
		return m.ReleaseAll()
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	var id string
	switch e.Type {
	case TypeKey:
		id = "key:" + e.Code
	case TypeButton:
		id = "button:" + e.B
	}
	release := id != "" && !e.Down
	if release && m.isHeld(id) < 0 {
		return nil // basılı olmayanın bırakılması yok sayılır
	}
	if !release && m.Allow != nil && !m.Allow(e) {
		m.blocked = true
		return nil
	}
	m.blocked = false
	switch e.Type {
	case TypeMove:
		mon := m.mon()
		x := mon.X + int(math.Round(clamp01(e.X)*float64(max(mon.W-1, 0))))
		y := mon.Y + int(math.Round(clamp01(e.Y)*float64(max(mon.H-1, 0))))
		m.lastX, m.lastY, m.hasLast = x, y, true
		return m.inj.Move(x, y)
	case TypeMoveBy:
		return m.inj.MoveBy(e.DX, e.DY)
	case TypeWheel:
		return m.inj.Wheel(e.DX, e.DY)
	case TypeText:
		return m.inj.Text(e.S)
	case TypeButton:
		m.track(id, e.Down)
		return m.inj.Button(e.B, e.Down)
	case TypeKey:
		k, ok := Keys[e.Code]
		if !ok {
			return nil
		}
		m.track(id, e.Down)
		return m.inj.Key(k.VK, k.Scan, k.Ext, e.Down)
	}
	return nil
}

// Held, basılı tuş ya da düğme olduğunu söyler.
func (m *Mapper) Held() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return len(m.held) > 0
}

func (m *Mapper) track(id string, down bool) {
	i := m.isHeld(id)
	switch {
	case down && i < 0:
		m.held = append(m.held, id)
	case !down && i >= 0:
		m.held = append(m.held[:i], m.held[i+1:]...)
	}
}

// ReleaseAll basılı tuş ve düğmeleri ters sırayla bırakır; uygulanamayan bırakmaları
// (hangi tuş/düğme olduğuyla) birleşik hata olarak döner.
func (m *Mapper) ReleaseAll() error {
	m.mu.Lock()
	defer m.mu.Unlock()
	var errs []error
	for i := len(m.held) - 1; i >= 0; i-- {
		id := m.held[i]
		var err error
		if b, ok := strings.CutPrefix(id, "button:"); ok {
			err = m.inj.Button(b, false)
		} else if c, ok := strings.CutPrefix(id, "key:"); ok {
			k := Keys[c]
			err = m.inj.Key(k.VK, k.Scan, k.Ext, false)
		}
		if err != nil {
			errs = append(errs, fmt.Errorf("%s: %w", id, err))
		}
	}
	m.held = nil
	return errors.Join(errs...)
}
