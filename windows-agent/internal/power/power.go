// Package power, PC'nin güç eylemlerini (kapatma, yeniden başlatma, uyku,
// hazırda bekletme, oturumu kapatma) yönetir. İşletim sistemi çağrıları OS
// arayüzünün arkasındadır; testler sahte bir uygulama kullanır.
package power

import (
	"errors"
	"fmt"
	"sync"
	"time"
)

// Action, zamanlanabilen güç eylemidir.
type Action string

const (
	ActionShutdown Action = "shutdown"
	ActionRestart  Action = "restart"
)

// MaxDelay, kapatma/yeniden başlatma için izin verilen en uzun gecikmedir.
const MaxDelay = 600 * time.Second

// SuspendDelay, uyku/hazırda bekletme isteğinin yanıtı kumandaya ulaşsın diye
// beklenen süredir.
const SuspendDelay = time.Second

var (
	ErrInvalidDelay  = errors.New("power: gecikme 0-600 sn aralığında olmalı")
	ErrInvalidAction = errors.New("power: bilinmeyen eylem")
	ErrUnsupported   = errors.New("power: bu cihazda desteklenmiyor")
	// ErrNoPending, işletim sisteminde iptal edilecek bir kapatma olmadığında
	// OS.Abort tarafından döndürülür.
	ErrNoPending = errors.New("power: bekleyen kapatma yok")
)

// OS, güç eylemlerinin işletim sistemi katmanıdır.
type OS interface {
	Shutdown(restart bool, delay time.Duration, force bool, message string) error
	Abort() error
	Suspend(hibernate bool) error
	Logoff(sessionID uint32, force bool) error
	HibernateAvailable() bool
}

// Pending, zamanlanmış bir kapatma veya yeniden başlatmadır.
type Pending struct {
	Action Action
	At     time.Time
}

// Controller, bekleyen kapatmanın durumunu tutar ve OS'u çağırır.
type Controller struct {
	os    OS
	now   func() time.Time
	after func(time.Duration, func())

	mu      sync.Mutex
	pending *Pending
}

// NewController bir denetleyici oluşturur. now veya after nil ise gerçek saat
// kullanılır.
func NewController(os OS, now func() time.Time, after func(time.Duration, func())) *Controller {
	if now == nil {
		now = time.Now
	}
	if after == nil {
		after = func(d time.Duration, fn func()) { time.AfterFunc(d, fn) }
	}
	return &Controller{os: os, now: now, after: after}
}

// Message, Windows'un kapatma uyarısında gösterilecek metni üretir.
func Message(action Action, requester string) string {
	verb := "kapatma"
	if action == ActionRestart {
		verb = "yeniden başlatma"
	}
	return fmt.Sprintf("Uzaktan Kontrol: %s tarafından %s istendi", requester, verb)
}

// Schedule bir kapatma veya yeniden başlatma zamanlar. Bekleyen bir istek
// varsa önce iptal edilir.
func (c *Controller) Schedule(action Action, delay time.Duration, force bool, requester string) (time.Time, error) {
	if action != ActionShutdown && action != ActionRestart {
		return time.Time{}, ErrInvalidAction
	}
	if delay < 0 || delay > MaxDelay {
		return time.Time{}, ErrInvalidDelay
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.livePendingLocked() != nil {
		if err := c.os.Abort(); err != nil && !errors.Is(err, ErrNoPending) {
			return time.Time{}, err
		}
		c.pending = nil
	}
	if err := c.os.Shutdown(action == ActionRestart, delay, force, Message(action, requester)); err != nil {
		return time.Time{}, err
	}
	at := c.now().Add(delay).UTC()
	c.pending = &Pending{Action: action, At: at}
	return at, nil
}

// Cancel bekleyen kapatmayı iptal eder; iptal edilecek bir şey yoksa false.
func (c *Controller) Cancel() (bool, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.livePendingLocked() == nil {
		return false, nil
	}
	err := c.os.Abort()
	if errors.Is(err, ErrNoPending) {
		c.pending = nil
		return false, nil
	}
	if err != nil {
		return false, err
	}
	c.pending = nil
	return true, nil
}

// State bekleyen kapatmayı döndürür (yoksa veya süresi geçtiyse nil).
func (c *Controller) State() *Pending {
	c.mu.Lock()
	defer c.mu.Unlock()
	p := c.livePendingLocked()
	if p == nil {
		return nil
	}
	cp := *p
	return &cp
}

func (c *Controller) livePendingLocked() *Pending {
	if c.pending == nil {
		return nil
	}
	if !c.now().Before(c.pending.At) {
		c.pending = nil
		return nil
	}
	return c.pending
}

// Suspend uykuyu veya hazırda bekletmeyi SuspendDelay sonra başlatır.
func (c *Controller) Suspend(hibernate bool) error {
	if hibernate && !c.os.HibernateAvailable() {
		return ErrUnsupported
	}
	c.after(SuspendDelay, func() { _ = c.os.Suspend(hibernate) })
	return nil
}

// HibernateAvailable hazırda bekletmenin açık olup olmadığını bildirir.
func (c *Controller) HibernateAvailable() bool { return c.os.HibernateAvailable() }

// Logoff verilen oturumu kapatır.
func (c *Controller) Logoff(sessionID uint32, force bool) error {
	return c.os.Logoff(sessionID, force)
}
