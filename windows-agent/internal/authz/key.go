package authz

import (
	"context"
	"errors"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/audit"
)

// Telefonun parmak iziyle onayı (7.6.0, ADR-0114). Anahtarı bir parola tanıtır; anahtar yalnız o
// parolanın bugün geçeceği yerde geçer.

// Grade bir kanıtın derecesidir; büyük olan küçüğün yerine geçer.
type Grade int

const (
	GradeNone Grade = iota
	// GradeUser: ekrandaki hesabın kendi Windows parolası.
	GradeUser
	// GradeAdmin: bir Windows yönetici hesabının parolası.
	GradeAdmin
	// GradeParent: ebeveyn parolası.
	GradeParent
)

// Grant bir kanıttır: derecesi ve sahibi (GradeUser: `ALAN\kullanıcı`, GradeAdmin: SID).
type Grant struct {
	Grade Grade
	Who   string
}

// SupportsKey: Yönetici Modu telefonun imzasıyla da açılabilir.
func (m *Manager) SupportsKey() bool { return m.o.Key != nil }

// keyGrant id'nin anahtarı şu an Yönetici Modu'nu açabiliyorsa kanıtıdır, yoksa boş. Bilgisayarda onay
// sorusu seçiliyken anahtar onun yerine geçmez.
func (m *Manager) keyGrant(id string) Grant {
	if m.o.Key == nil {
		return Grant{}
	}
	g := m.o.Key(id)
	need := GradeUser
	if _, locked := m.LockedBy(id); locked {
		need = GradeParent
	} else if m.AccountRequired() {
		need = GradeAdmin
	} else if m.method() == "prompt" {
		return Grant{}
	}
	if g.Grade < need {
		return Grant{}
	}
	if g.Grade == GradeUser { // ekranda artık başkası varsa onun parolası istenir
		if user, err := m.consoleUser(); err != nil || !strings.EqualFold(user, g.Who) {
			return Grant{}
		}
	}
	return g
}

// KeyUsable: id parola yerine telefonunun imzasıyla onaylayabilir.
func (m *Manager) KeyUsable(id string) bool { return m.keyGrant(id).Grade != GradeNone }

// BeginKey Yönetici Modu'nu telefonun imzasıyla açar; verify imzayı doğrular.
func (m *Manager) BeginKey(ctx context.Context, s Subject, verify func() error, idle time.Duration) (Status, error) {
	return m.begin(ctx, s, "", nil, verify, idle)
}

func (m *Manager) approveKey(s Subject, verify func() error) (string, Grant, error) {
	if m.o.DB == nil || m.o.Audit == nil {
		return "", Grant{}, ErrAuditUnavailable
	}
	if err := verify(); err != nil {
		return "", Grant{}, err
	}
	g := m.keyGrant(s.ID) // imzadan sonra: arada konan sınır ve kilit de sayılır
	if g.Grade == GradeNone {
		return "", Grant{}, ErrSignature
	}
	user, _ := m.consoleUser()
	return user, g, nil
}

// SessionGrant id'nin açık yetkisini veren kanıttır; anahtarla açılmışsa boştur, anahtar yeni bir
// anahtarı tanıtamaz.
func (m *Manager) SessionGrant(id string) Grant {
	m.mu.Lock()
	defer m.mu.Unlock()
	if s := m.live(id); s != nil && s.via != "key" {
		return s.grant
	}
	return Grant{}
}

// Prove parolayı doğrular ve hangi kanıt olduğunu döner; yetki açmaz. account boşsa parola ebeveynindir,
// yönetici hesabı istenmiyorsa ekrandaki hesabınki de geçer. Sonuç günlüğe yazılır.
func (m *Manager) Prove(ctx context.Context, s Subject, action, account, password string) (g Grant, err error) {
	defer func() {
		result, detail := audit.ResultAllowed, ""
		if err != nil {
			result, detail = audit.ResultDenied, resultOf(err)
		}
		m.Record(s, action, result, detail)
	}()
	if m.o.DB == nil || m.o.Audit == nil {
		return g, ErrAuditUnavailable
	}
	if password == "" {
		return g, ErrPasswordRequired
	}
	_, locked := m.LockedBy(s.ID)
	if account != "" {
		if locked {
			return g, ErrLocked
		}
		if m.o.Admins == nil {
			return g, ErrNotAdmin
		}
		err = m.Try(s.Key(), func() error {
			sid, err := m.o.Admins.VerifyAdmin(account, password)
			g = Grant{Grade: GradeAdmin, Who: sid}
			return err
		})
		return g, err
	}
	own := !locked && !m.AccountRequired() && m.o.Verifier != nil
	if !own && !m.parentSet() {
		return g, ErrAccountRequired
	}
	err = m.Try(s.Key(), func() error {
		bad := errors.New("parola yanlış")
		if m.parentSet() && m.o.Parent(password) == nil {
			g = Grant{Grade: GradeParent}
			return nil
		}
		if !own {
			return bad
		}
		user, err := m.consoleUser()
		if err != nil || m.o.Verifier.Verify(user, password) != nil {
			return bad
		}
		g = Grant{Grade: GradeUser, Who: user}
		return nil
	})
	return g, err
}
