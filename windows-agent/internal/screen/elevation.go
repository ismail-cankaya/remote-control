package screen

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sync"
	"time"
)

// Yönetici kontrolü onayı (ADR-0028, protocol/README.md §5.10).
const (
	MaxPasswordAttempts = 5
	LockoutDuration     = 5 * time.Minute
	DefaultPromptWait   = 60 * time.Second
)

// Onay hataları; sunucu bunları protokol kodlarına eşler.
var (
	ErrPasswordRequired = errors.New("screen: parola gerekli")
	ErrRejected         = errors.New("screen: PC'de reddedildi")
	ErrPromptTimeout    = errors.New("screen: PC'de yanıt verilmedi")
	ErrNoSession        = errors.New("screen: kullanıcı oturumu yok")
	ErrElevateBusy      = errors.New("screen: onay isteği zaten sürüyor")
)

// BadPasswordError: parola yanlış; Remaining kilide kadar kalan deneme.
type BadPasswordError struct{ Remaining int }

func (e *BadPasswordError) Error() string {
	return fmt.Sprintf("screen: parola yanlış (kalan deneme %d)", e.Remaining)
}

// LockedOutError: çok fazla hatalı deneme; RetryAfter sonra yeniden denenebilir.
type LockedOutError struct{ RetryAfter time.Duration }

func (e *LockedOutError) Error() string {
	return fmt.Sprintf("screen: kilitli (%s sonra)", e.RetryAfter)
}

// Verifier, Windows parolasını doğrular (LogonUserW). Hata parolayı içerebilir; çağıran
// onu günlüğe ya da kumandaya geçirmez.
type Verifier interface {
	Verify(domainUser, password string) error
}

// lockout, başarısız parola denemelerini sayar. Yönetici genelindedir: yayını yeniden
// başlatmak kilidi sıfırlamaz.
type lockout struct {
	mu          sync.Mutex
	fails       int
	lockedUntil time.Time
}

// check kilitliyse kalan süreyi döner.
func (l *lockout) check(now time.Time) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	if now.Before(l.lockedUntil) {
		return &LockedOutError{RetryAfter: l.lockedUntil.Sub(now)}
	}
	if !l.lockedUntil.IsZero() { // kilit bitti: sayaç baştan
		l.lockedUntil, l.fails = time.Time{}, 0
	}
	return nil
}

func (l *lockout) fail(now time.Time) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.fails++
	rem := MaxPasswordAttempts - l.fails
	if rem <= 0 {
		rem = 0
		l.lockedUntil = now.Add(LockoutDuration)
	}
	return &BadPasswordError{Remaining: rem}
}

func (l *lockout) success() {
	l.mu.Lock()
	l.fails = 0
	l.mu.Unlock()
}

func (m *Manager) now() time.Time {
	if m.d.Now != nil {
		return m.d.Now()
	}
	return time.Now()
}

// Approved, etkin yayında yönetici kontrolü onaylı mı.
func (m *Manager) Approved() bool {
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	if a == nil {
		return false
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.approved
}

// Elevate yönetici kontrolünü onaylatır: yöntem "password" ise etkin oturum kullanıcısının
// Windows parolası, "prompt" ise PC'de soru. Başarıda yardımcıya screen.setApproved ve
// sahibine screen.elevated gider. Onay yayın boyunca geçerlidir.
func (m *Manager) Elevate(ctx context.Context, owner Owner, password *string) error {
	a, err := m.owned(owner)
	if err != nil {
		return err
	}
	a.mu.Lock()
	if a.approved {
		a.mu.Unlock()
		owner.SendEvent("screen.elevated", struct{}{})
		return nil
	}
	if a.elevating {
		a.mu.Unlock()
		return ErrElevateBusy
	}
	a.elevating = true
	a.mu.Unlock()
	defer func() {
		a.mu.Lock()
		a.elevating = false
		a.mu.Unlock()
	}()

	method := m.elevationMethod()
	switch method {
	case "prompt":
		// Soru açılmadan basılı tuş/düğme kalmasın; soru boyunca giriş düşer (onInput).
		a.mu.Lock()
		a.prompting = true
		nerr := a.l.Control.Notify("screen.input", map[string]string{"t": "releaseAll"})
		a.mu.Unlock()
		if nerr != nil {
			m.d.Log.Debug("giriş bırakılamadı", "err", nerr)
		}
		err = m.confirmOnPC(ctx, owner.Name())
		a.mu.Lock()
		a.prompting = false
		a.mu.Unlock()
	default:
		err = m.checkPassword(a, password)
	}
	if err != nil {
		m.d.Log.Info("yönetici kontrolü onaylanmadı", "method", method, "viewer", owner.Name(), "result", elevateResult(err))
		return err
	}
	cctx, cancel := context.WithTimeout(ctx, m.d.CallTimeout)
	defer cancel()
	if _, err := a.l.Control.Call(cctx, "screen.setApproved", map[string]bool{"approved": true}); err != nil {
		return fmt.Errorf("screen.setApproved: %w", err)
	}
	a.mu.Lock()
	a.approved = true
	hide := a.hideIndicator
	a.mu.Unlock()
	m.d.Log.Info("yönetici kontrolü onaylandı", "method", method, "viewer", owner.Name())
	if hide {
		m.indicator(false, owner.Name())
		m.d.Log.Info("göstergesiz yayın (yönetici bağlantısı)", "method", method, "viewer", owner.Name())
	}
	owner.SendEvent("screen.elevated", struct{}{})
	return nil
}

// elevateResult günlük için hatanın parolasız özetidir.
func elevateResult(err error) string {
	var bp *BadPasswordError
	var lo *LockedOutError
	switch {
	case errors.As(err, &bp):
		return fmt.Sprintf("bad_password (kalan %d)", bp.Remaining)
	case errors.As(err, &lo):
		return "locked_out"
	case errors.Is(err, ErrRejected):
		return "rejected"
	case errors.Is(err, ErrPromptTimeout):
		return "timeout"
	case errors.Is(err, ErrNoSession):
		return "no_session"
	case errors.Is(err, ErrPasswordRequired):
		return "password_required"
	}
	return "error"
}

func (m *Manager) checkPassword(a *active, password *string) error {
	if password == nil || *password == "" {
		return ErrPasswordRequired
	}
	if err := m.lock.check(m.now()); err != nil {
		return err
	}
	if m.d.Verifier == nil || m.d.ConsoleUser == nil {
		return errors.New("screen: parola doğrulama yok")
	}
	user, err := m.d.ConsoleUser(a.sessionID)
	if err != nil {
		m.d.Log.Warn("oturum kullanıcısı bulunamadı", "err", err)
		return ErrNoSession
	}
	if err := m.d.Verifier.Verify(user, *password); err != nil {
		return m.lock.fail(m.now()) // doğrulayıcının hatası parolayı içerebilir: atılır
	}
	m.lock.success()
	return nil
}

func (m *Manager) confirmOnPC(ctx context.Context, viewer string) error {
	uh := m.userHelper()
	if uh == nil {
		return ErrNoSession
	}
	wait := m.d.PromptTimeout
	if wait <= 0 {
		wait = DefaultPromptWait
	}
	cctx, cancel := context.WithTimeout(ctx, wait+2*time.Second) // yardımcı kendi 60 sn'sini bildirir
	defer cancel()
	raw, err := uh.Call(cctx, "screen.confirm", map[string]string{"viewer": viewer})
	if err != nil {
		if cctx.Err() != nil && ctx.Err() == nil {
			return ErrPromptTimeout
		}
		return fmt.Errorf("screen.confirm: %w", err)
	}
	var res struct {
		Approved bool   `json:"approved"`
		Reason   string `json:"reason"`
	}
	if err := json.Unmarshal(raw, &res); err != nil {
		return fmt.Errorf("screen.confirm yanıtı: %w", err)
	}
	switch {
	case res.Approved:
		return nil
	case res.Reason == "timeout":
		return ErrPromptTimeout
	}
	return ErrRejected
}
