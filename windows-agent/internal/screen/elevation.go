package screen

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"remotecontrol/windows-agent/internal/authz"
)

// DefaultPromptWait, bilgisayardaki onay sorusunun süresidir.
const DefaultPromptWait = 60 * time.Second

// Approved, etkin yayında yönetici kontrolü açık mı.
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

// Elevate yayının sahibi için Yönetici Modu'nu açar (ADR-0063) ve yayına uygular. Yetki
// yayına değil kumandaya aittir: süresi dolunca SyncElevation onu geri alır.
func (m *Manager) Elevate(ctx context.Context, owner Owner, password *string) error {
	a, err := m.owned(owner)
	if err != nil {
		return err
	}
	// Onaydan önce okunur: onay açılınca SyncElevation'ı yetki bildirimi de çalıştırır.
	a.mu.Lock()
	had := a.approved
	a.mu.Unlock()
	if err := owner.Elevate(ctx, password); err != nil {
		return err
	}
	if had {
		owner.SendEvent("screen.elevated", struct{}{})
		return nil
	}
	return m.SyncElevation(ctx)
}

// SyncElevation yayını, sahibinin o anki yetkisine uydurur. Yetki gelince yardımcıya
// screen.setApproved ve sahibine screen.elevated gider; bitince yayın sürer ama yönetici
// pencereleri ve güvenli ekran kapanır, gösterge geri gelir.
func (m *Manager) SyncElevation(ctx context.Context) error {
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	if a == nil {
		return nil
	}
	a.elevMu.Lock()
	defer a.elevMu.Unlock()
	if _, err := m.owned(a.owner); err != nil {
		return nil // bu arada durdu
	}
	want := a.owner.Elevated()
	a.mu.Lock()
	had, hide := a.approved, a.hideIndicator && !m.watched.Load() && !a.recording
	if had && !want {
		a.approved = false
	}
	a.mu.Unlock()
	if want == had {
		return nil
	}
	if !want {
		if hide {
			m.indicator(true, a.owner.Name())
		}
		if err := a.l.Control.Notify("screen.input", map[string]string{"t": "releaseAll"}); err != nil {
			m.d.Log.Debug("giriş bırakılamadı", "err", err)
		}
	}
	cctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), m.d.CallTimeout)
	defer cancel()
	if _, err := a.l.Control.Call(cctx, "screen.setApproved", map[string]bool{"approved": want}); err != nil {
		if !want {
			go m.stopActive(a, "error") // geri alınamayan yetkiyle yayın sürmesin
		}
		return fmt.Errorf("screen.setApproved: %w", err)
	}
	if !want {
		m.d.Log.Info("yayında yönetici kontrolü kapandı", "viewer", a.owner.Name())
		return nil
	}
	a.mu.Lock()
	a.approved = true
	a.mu.Unlock()
	m.d.Log.Info("yayında yönetici kontrolü açıldı", "viewer", a.owner.Name())
	if hide {
		m.indicator(false, a.owner.Name())
		m.d.Log.Info("göstergesiz yayın (yönetici bağlantısı)", "viewer", a.owner.Name())
	}
	a.owner.SendEvent("screen.elevated", struct{}{})
	return nil
}

// SetWatched, görüşme sürerken (on) göstergesiz yayının göstergesini açar; görüşme bitince yayın
// hâlâ göstergesiz ve onaylıysa yeniden gizler (ADR-0067).
func (m *Manager) SetWatched(on bool) {
	m.watched.Store(on)
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	if a == nil {
		return
	}
	a.elevMu.Lock()
	defer a.elevMu.Unlock()
	if _, err := m.owned(a.owner); err != nil {
		return // bu arada durdu
	}
	a.mu.Lock()
	hidden := a.approved && a.hideIndicator && !a.recording
	a.mu.Unlock()
	if hidden {
		m.indicator(on, a.owner.Name())
	}
}

func (m *Manager) syncLater() {
	go func() {
		if err := m.SyncElevation(context.Background()); err != nil {
			m.d.Log.Warn("yönetici kontrolü uygulanamadı", "err", err)
		}
	}()
}

// ConfirmOnPC bilgisayarda onay sorusu açar. Soru izlenen masaüstünde olduğu için, yayın
// kimin olursa olsun soru boyunca giriş iletilmez ve basılı tuşlar bırakılır.
func (m *Manager) ConfirmOnPC(ctx context.Context, viewer string) error {
	uh := m.userHelper()
	if uh == nil {
		return authz.ErrNoSession
	}
	m.setPrompting(true)
	defer m.setPrompting(false)
	wait := m.d.PromptTimeout
	if wait <= 0 {
		wait = DefaultPromptWait
	}
	cctx, cancel := context.WithTimeout(ctx, wait+2*time.Second) // yardımcı kendi 60 sn'sini bildirir
	defer cancel()
	raw, err := uh.Call(cctx, "screen.confirm", map[string]string{"viewer": viewer})
	if err != nil {
		if cctx.Err() != nil && ctx.Err() == nil {
			return authz.ErrPromptTimeout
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
		return authz.ErrPromptTimeout
	}
	return authz.ErrRejected
}

// Prompt, bilgisayarda açılan başka bir onay sorusu boyunca yayının girişini keser.
func (m *Manager) Prompt() (release func()) {
	m.setPrompting(true)
	return func() { m.setPrompting(false) }
}

// setPrompting soru sayacını değiştirir; ilk soruda etkin yayının basılı tuşları bırakılır.
func (m *Manager) setPrompting(on bool) {
	m.mu.Lock()
	a := m.cur
	m.mu.Unlock()
	if a != nil {
		a.mu.Lock() // süren giriş bitsin, sonraki sayacı görsün
		defer a.mu.Unlock()
	}
	if !on {
		m.prompts.Add(-1)
		return
	}
	if m.prompts.Add(1) == 1 && a != nil {
		if err := a.l.Control.Notify("screen.input", map[string]string{"t": "releaseAll"}); err != nil {
			m.d.Log.Debug("giriş bırakılamadı", "err", err)
		}
	}
}
