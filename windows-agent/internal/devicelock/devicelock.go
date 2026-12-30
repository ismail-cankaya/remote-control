// Package devicelock, bu bilgisayarın ayar kilididir (ADR-0105). Kilidi eşleşmiş bir kumanda ister,
// bilgisayarda ebeveyn parolasıyla bir kez onaylanır. Kilitli hesap ekrandayken Yönetici Modu'nu
// yalnız ebeveyn parolası açar; bunu authz uygular.
package devicelock

import (
	"database/sql"
	"encoding/json"
	"errors"
	"slices"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/parent"
)

// RequestTTL: yanıtlanmayan istek bu kadar bekler.
const RequestTTL = 10 * time.Minute

var (
	// ErrOther: kilidi başka bir kumanda yönetiyor ya da istemiş.
	ErrOther = errors.New("devicelock: başka yönetici")
	// ErrNone: bekleyen istek ya da kilit yok.
	ErrNone = errors.New("devicelock: istek yok")
	// ErrAccounts: seçilen hesap kilitlenemez.
	ErrAccounts = errors.New("devicelock: geçersiz hesap")
)

// Lock bir kilit ya da kilit isteğidir.
type Lock struct {
	Manager  string // kumandanın kimliği; eşleşmesi kaldırıldıysa boş
	Name     string
	Accounts []string // kilitli hesapların SID'leri
}

// Options bağımlılıklardır.
type Options struct {
	DB       *db.DB
	Accounts func() ([]parent.Account, error)
	// Console ekrandaki hesabın SID'idir; kimse yoksa ya da bulunamazsa hata döner.
	Console func() (string, error)
	// Changed durum değişince kilit dışında çağrılır.
	Changed func()
	TTL     time.Duration // 0 → RequestTTL
}

// Service kilidin sahibidir.
type Service struct {
	o     Options
	mu    sync.Mutex
	lock  *Lock
	req   *Lock
	until time.Time
	timer *time.Timer
}

const schema = `CREATE TABLE device_lock (
	id INTEGER PRIMARY KEY CHECK (id = 1),
	manager TEXT NOT NULL,
	name TEXT NOT NULL,
	accounts TEXT NOT NULL
)`

// Open kilidi okur.
func Open(o Options) (*Service, error) {
	if o.TTL == 0 {
		o.TTL = RequestTTL
	}
	if err := o.DB.Migrate("devicelock", schema); err != nil {
		return nil, err
	}
	s := &Service{o: o}
	var l Lock
	var accounts string
	err := o.DB.QueryRow(`SELECT manager, name, accounts FROM device_lock WHERE id = 1`).Scan(&l.Manager, &l.Name, &accounts)
	switch {
	case errors.Is(err, sql.ErrNoRows):
		return s, nil
	case err != nil:
		return nil, err
	}
	if err := json.Unmarshal([]byte(accounts), &l.Accounts); err != nil {
		return nil, err
	}
	s.lock = &l
	return s, nil
}

func (l *Lock) clone() *Lock {
	if l == nil {
		return nil
	}
	c := *l
	c.Accounts = slices.Clone(l.Accounts)
	return &c
}

// Lock geçerli kilittir; yoksa nil.
func (s *Service) Lock() *Lock {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.lock.clone()
}

// Request bekleyen istektir; yoksa nil.
func (s *Service) Request() (*Lock, time.Time) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.req.clone(), s.until
}

// Lockable kilitlenebilen hesaplardır: yönetici olmayanlar.
func (s *Service) Lockable() ([]parent.Account, error) {
	list, err := s.o.Accounts()
	if err != nil {
		return nil, err
	}
	return slices.DeleteFunc(list, func(a parent.Account) bool { return a.Admin }), nil
}

// Effective: kilit var ve ekrandaki hesap için geçerli. Ekranda kimse yoksa ya da hesap
// bulunamadıysa da geçerlidir.
func (s *Service) Effective() bool {
	l := s.Lock()
	if l == nil {
		return false
	}
	sid, err := s.o.Console()
	return err != nil || slices.Contains(l.Accounts, sid)
}

// LockedBy, client (yerel kanalda boş) için kilit geçerliyse yöneticinin adını verir.
func (s *Service) LockedBy(client string) (name string, locked bool) {
	l := s.Lock()
	if l == nil || client != "" && client == l.Manager || !s.Effective() {
		return "", false
	}
	return l.Name, true
}

func (s *Service) check(accounts []string) error {
	if len(accounts) == 0 {
		return ErrAccounts
	}
	list, err := s.Lockable()
	if err != nil {
		return err
	}
	for _, sid := range accounts {
		if !slices.ContainsFunc(list, func(a parent.Account) bool { return a.SID == sid }) {
			return ErrAccounts
		}
	}
	return nil
}

// Ask onay ister. Kilidi zaten yöneten kumandanın isteği onaysız uygulanır; asked o zaman false.
func (s *Service) Ask(l Lock) (asked bool, err error) {
	if err := s.check(l.Accounts); err != nil {
		return false, err
	}
	s.mu.Lock()
	switch {
	case s.lock != nil && s.lock.Manager == l.Manager:
		err = s.save(l.clone())
	case s.lock != nil && s.lock.Manager != "", s.req != nil && s.req.Manager != l.Manager:
		err = ErrOther
	default:
		asked = true
		s.req, s.until = l.clone(), time.Now().Add(s.o.TTL)
		if s.timer != nil {
			s.timer.Stop()
		}
		req := s.req
		s.timer = time.AfterFunc(s.o.TTL, func() { s.drop(func() bool { return s.req == req }) })
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return asked, err
}

// drop, when doğruysa bekleyen isteği siler.
func (s *Service) drop(when func() bool) bool {
	s.mu.Lock()
	ok := s.req != nil && when()
	if ok {
		s.req = nil
		s.timer.Stop()
	}
	s.mu.Unlock()
	if ok {
		s.changed()
	}
	return ok
}

// Cancel kumandanın kendi isteğini geri alır.
func (s *Service) Cancel(manager string) {
	s.drop(func() bool { return s.req.Manager == manager })
}

// Deny bekleyen isteği reddeder.
func (s *Service) Deny() bool { return s.drop(func() bool { return true }) }

// Approve, onaylayanın gördüğü isteği kilide çevirir. Parola bundan önce doğrulanmış olmalıdır.
func (s *Service) Approve(manager string) error {
	s.mu.Lock()
	if s.req == nil || s.req.Manager != manager {
		s.mu.Unlock()
		return ErrNone
	}
	err := s.save(s.req)
	if err == nil {
		s.req = nil
		s.timer.Stop()
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// Remove kilidi kaldırır; olmayan kilitte ErrNone.
func (s *Service) Remove() error {
	s.mu.Lock()
	if s.lock == nil {
		s.mu.Unlock()
		return ErrNone
	}
	_, err := s.o.DB.Exec(`DELETE FROM device_lock`)
	if err == nil {
		s.lock = nil
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// Forget eşleşmesi kaldırılan kumandanın yöneticiliğini ve isteğini siler. Kilit kalır; onu ebeveyn
// parolası açar ve başka bir kumanda yeniden onayla üstlenebilir.
func (s *Service) Forget(manager string) error {
	s.Cancel(manager)
	s.mu.Lock()
	var err error
	mine := s.lock != nil && manager != "" && s.lock.Manager == manager
	if mine {
		l := s.lock.clone()
		l.Manager = ""
		err = s.save(l)
	}
	s.mu.Unlock()
	if mine && err == nil {
		s.changed()
	}
	return err
}

// save s.mu altında çağrılır.
func (s *Service) save(l *Lock) error {
	accounts, err := json.Marshal(l.Accounts)
	if err != nil {
		return err
	}
	if _, err := s.o.DB.Exec(`INSERT INTO device_lock (id, manager, name, accounts) VALUES (1, ?, ?, ?)
		ON CONFLICT (id) DO UPDATE SET manager = excluded.manager, name = excluded.name, accounts = excluded.accounts`,
		l.Manager, l.Name, string(accounts)); err != nil {
		return err
	}
	s.lock = l
	return nil
}

func (s *Service) changed() {
	if s.o.Changed != nil {
		s.o.Changed()
	}
}
