package balance

import (
	"errors"
	"slices"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"

	"remotecontrol/windows-agent/internal/authz"
)

// Çocuk profilleri (5.6.4, ADR-0073). Profil, Windows hesabı olmayan bir hesaptır: kendi süresi,
// sınırları ve istisnaları vardır. Bir Windows hesabına bağlanınca orada geçen süre profile yazılır
// ve profilin sınırları uygulanır.

const (
	kidPrefix = "child:"
	maxKids   = 10
	maxKid    = 40
)

// Ages, profilin yaş aralıklarıdır; boş: belirtilmedi. Yalnız önerilen ayarları seçer.
var Ages = []string{"2-4", "5-7", "8-12", "13-17"}

// ErrName: bu adda başka bir çocuk var.
var ErrName = errors.New("balance: ad kullanılıyor")

// who, Windows hesabında o an süresi işleyen hesaptır: çocuğun profili ya da kendisi. Ebeveyn
// kullanırken hesabın kendisidir. e.mu altında çağrılır.
func (e *Engine) who(sid string) *account {
	a := e.accounts[sid]
	if a == nil || a.profile == "" || a.parentUses() {
		return a
	}
	if kid := e.accounts[a.profile]; kid != nil {
		return kid
	}
	return a
}

func kidName(name string) (string, bool) {
	name = strings.TrimSpace(name)
	n := utf8.RuneCountInString(name)
	return name, n > 0 && n <= maxKid && utf8.ValidString(name) && !strings.ContainsFunc(name, func(r rune) bool { return r == '\\' || !unicode.IsPrint(r) })
}

// SaveKid profili ekler (sid boş) ya da adını ve yaşını değiştirir; numarasını döner.
func (e *Engine) SaveKid(sid, name, age string) (string, error) {
	name, ok := kidName(name)
	if !ok || age != "" && !slices.Contains(Ages, age) {
		return "", ErrInvalid
	}
	e.mu.Lock()
	err := func() error {
		count, last := 0, 0
		for _, a := range e.accounts {
			if !a.kid {
				continue
			}
			count++
			n, _ := strconv.Atoi(strings.TrimPrefix(a.sid, kidPrefix))
			last = max(last, n)
			if a.sid != sid && strings.EqualFold(a.name, name) {
				return ErrName
			}
		}
		a := e.accounts[sid]
		if sid == "" {
			if count >= maxKids {
				return ErrTooMany
			}
			sid = kidPrefix + strconv.Itoa(last+1)
			a = newAccount(sid, name)
			a.kid = true
			e.roll(a, e.o.Now().Round(0))
		} else if a == nil || !a.kid {
			return ErrUnknown
		}
		if err := e.s.saveKid(a, name, age); err != nil {
			return err
		}
		a.name, a.age = name, age
		e.accounts[sid] = a
		return nil
	}()
	e.mu.Unlock()
	if err != nil {
		return "", err
	}
	e.changed()
	return sid, nil
}

// RemoveKid profili, sınırlarını ve kullanım kaydını siler; bağlı olduğu hesaplar profilsiz kalır.
func (e *Engine) RemoveKid(sid string) error {
	e.mu.Lock()
	err := func() error {
		a := e.accounts[sid]
		if a == nil || !a.kid {
			return ErrUnknown
		}
		if err := e.s.removeKid(sid); err != nil {
			return err
		}
		for _, q := range a.asks {
			if q.State == AskPending {
				e.gone = append(e.gone, q.ID)
			}
		}
		for _, q := range a.wants {
			e.gone = append(e.gone, q.ID)
		}
		for _, t := range a.tasks {
			if t.State == TaskWaiting {
				e.gone = append(e.gone, t.ID)
			}
		}
		delete(e.accounts, sid)
		for _, x := range e.accounts {
			if x.profile == sid {
				x.profile = ""
			}
		}
		return nil
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

// SetProfile Windows hesabını bir çocuğa bağlar; kid boşsa ayırır. Hesabın kendi sınırları bağlıyken
// uygulanmaz.
func (e *Engine) SetProfile(sid, kid string) error {
	list, err := e.o.Accounts()
	if err != nil {
		return err
	}
	e.mu.Lock()
	err = func() error {
		a := e.accounts[sid]
		if a == nil {
			i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid })
			if i < 0 {
				return ErrUnknown
			}
			a = newAccount(sid, list[i].Name)
			e.roll(a, e.o.Now().Round(0))
		}
		if a.kid || kid != "" && !e.isKid(kid) {
			return ErrUnknown
		}
		if kid != "" && !a.shared && !e.otherAdmin(sid, list) {
			return ErrNoOtherAdmin
		}
		if err := e.s.saveProfile(a, kid); err != nil {
			return err
		}
		a.profile = kid
		e.accounts[sid] = a
		return nil
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (e *Engine) isKid(sid string) bool {
	a := e.accounts[sid]
	return a != nil && a.kid
}

// pickKid "Şimdi çocuk kullanıyor" açılırken çocuğu seçer. Çocuk kullanırken başkasını seçmek
// (kardeşinin süresine geçmek) yetki ister.
func (e *Engine) pickKid(a *account, kid string, admin bool) error {
	if kid == "" || kid == a.profile {
		return nil
	}
	if !e.isKid(kid) {
		return ErrUnknown
	}
	if a.child == ChildOn && !admin {
		return authz.ErrAdminRequired
	}
	if err := e.s.saveProfile(a, kid); err != nil {
		return err
	}
	a.profile = kid
	return nil
}

func (s store) saveKid(a *account, name, age string) error {
	_, err := s.db.Exec(`INSERT INTO balance_accounts (sid, name, zone, day, kid, age) VALUES (?, ?, ?, ?, 1, ?)
		ON CONFLICT (sid) DO UPDATE SET name = excluded.name, kid = 1, age = excluded.age`, a.sid, name, a.zone, a.day, age)
	return err
}

func (s store) removeKid(sid string) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, q := range []string{
		`DELETE FROM balance_asks WHERE sid = ?`,
		`DELETE FROM balance_rules WHERE sid = ?`,
		`DELETE FROM balance_exempt WHERE sid = ?`,
		`DELETE FROM balance_extra WHERE sid = ?`,
		`DELETE FROM balance_tasks WHERE sid = ?`,
		`DELETE FROM balance_gate WHERE sid = ?`,
		`DELETE FROM balance_known_apps WHERE sid = ?`,
		`DELETE FROM balance_app_asks WHERE sid = ?`,
		`DELETE FROM balance_usage WHERE sid = ?`,
		`DELETE FROM balance_accounts WHERE sid = ?`,
		`UPDATE balance_accounts SET profile = '' WHERE profile = ?`,
	} {
		if _, err := tx.Exec(q, sid); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s store) saveProfile(a *account, kid string) error {
	if err := s.saveAccount(a); err != nil {
		return err
	}
	_, err := s.db.Exec(`UPDATE balance_accounts SET profile = ? WHERE sid = ?`, kid, a.sid)
	return err
}
