// Package devicelock, bu bilgisayarın ayar kilididir (ADR-0105). Kilidi eşleşmiş bir kumanda ister,
// bilgisayarda ebeveyn parolasıyla bir kez onaylanır. Kilitli hesap ekrandayken Yönetici Modu'nu
// yalnız ebeveyn parolası açar; bunu authz uygular. "Birine ver" ile verilen hesapta kilit yalnız
// hesap başkasındayken geçerlidir (ADR-0106).
package devicelock

import (
	"crypto/rand"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"math/big"
	"slices"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/parent"
)

// Functions kilitlenebilen işlevlerdir. Bunları bu bilgisayarın uygulaması kapatır: istekler öbür
// cihaza doğrudan gider, servis görmez. App uygulamanın tamamıdır (ADR-0110).
var Functions = []string{"screen", "files", "messages", "camera", "audio", "power", App}

// App kilitliyken uygulamada yalnız kilit ekranı kalır.
const App = "app"

// RequestTTL: yanıtlanmayan istek bu kadar bekler.
const RequestTTL = 10 * time.Minute

const (
	// PermitTime: verilen iznin süresi.
	PermitTime = 10 * time.Minute
	// askPause: reddedilen istek bu kadar sonra yinelenebilir.
	askPause = time.Minute
	// maxBackups: en çok bu kadar yedek yönetici olur.
	maxBackups = 4
	codeDigits = 12
)

var (
	// ErrOther: kilidi başka bir kumanda yönetiyor ya da istemiş.
	ErrOther = errors.New("devicelock: başka yönetici")
	// ErrNone: bekleyen istek ya da kilit yok.
	ErrNone = errors.New("devicelock: istek yok")
	// ErrAccounts: seçilen hesap kilitlenemez.
	ErrAccounts = errors.New("devicelock: geçersiz hesap")
	// ErrFunctions: bilinmeyen işlev.
	ErrFunctions = errors.New("devicelock: geçersiz işlev")
	// ErrSoon: izin az önce reddedildi.
	ErrSoon = errors.New("devicelock: çok erken")
	// ErrManager: yönetici eklenemez ya da son yönetici çıkarılamaz.
	ErrManager = errors.New("devicelock: yönetici değiştirilemez")
)

// Lock bir kilit ya da kilit isteğidir.
type Lock struct {
	Manager  string // kumandanın kimliği; eşleşmesi kaldırıldıysa boş
	Name     string
	Accounts []string // kilitli hesapların SID'leri
	// Own: yalnız başkasına verilince kilitlenenler; Accounts'un alt kümesi. Ask doldurur.
	Own []string
	// Functions, ayarlarla birlikte kapanan işlevlerdir (ADR-0109). Ask'ta nil: değişmez.
	Functions []string
	// Backups kilidi Manager gibi yöneten öteki kumandalardır.
	Backups []Manager
	// Code kurtarma kodunun özetidir; nil: kod alınmamış.
	Code *parent.Digest
}

// Manager kilidi yöneten kumandadır.
type Manager struct{ ID, Name string }

// Manages: kumanda kilidi yönetiyor.
func (l *Lock) Manages(client string) bool {
	return client != "" && (client == l.Manager || slices.ContainsFunc(l.Backups, func(m Manager) bool { return m.ID == client }))
}

// Managers kilidi yönetenlerdir; ilki kuran.
func (l *Lock) Managers() []Manager {
	var out []Manager
	if l.Manager != "" {
		out = append(out, Manager{l.Manager, l.Name})
	}
	return append(out, l.Backups...)
}

// Options bağımlılıklardır.
type Options struct {
	DB       *db.DB
	Accounts func() ([]parent.Account, error)
	// Console ekrandaki hesabın SID'idir; kimse yoksa ya da bulunamazsa hata döner.
	Console func() (string, error)
	// Handed: hesap "Birine ver" ile verilebiliyor ve şu an başkasında; nil → hiçbiri.
	Handed func(sid string) (own, given bool)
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
	was   bool // son bildirilen Effective

	asked       time.Time // bekleyen izin isteği; sıfır: yok
	denied      time.Time
	permit      time.Time // iznin sonu
	permitSID   string    // izin yalnız bu hesap ekrandayken geçerli
	permitTimer *time.Timer
}

var schema = []string{`CREATE TABLE device_lock (
	id INTEGER PRIMARY KEY CHECK (id = 1),
	manager TEXT NOT NULL,
	name TEXT NOT NULL,
	accounts TEXT NOT NULL
)`, `ALTER TABLE device_lock ADD COLUMN own TEXT NOT NULL DEFAULT '[]'`,
	`ALTER TABLE device_lock ADD COLUMN backups TEXT NOT NULL DEFAULT '[]'`,
	`ALTER TABLE device_lock ADD COLUMN code TEXT NOT NULL DEFAULT 'null'`,
	`ALTER TABLE device_lock ADD COLUMN functions TEXT NOT NULL DEFAULT '[]'`}

// Open kilidi okur.
func Open(o Options) (*Service, error) {
	if o.TTL == 0 {
		o.TTL = RequestTTL
	}
	if err := o.DB.Migrate("devicelock", schema...); err != nil {
		return nil, err
	}
	if o.Handed == nil {
		o.Handed = func(string) (own, given bool) { return false, false }
	}
	s := &Service{o: o}
	var l Lock
	var accounts, own, backups, code, functions string
	err := o.DB.QueryRow(`SELECT manager, name, accounts, own, backups, code, functions FROM device_lock WHERE id = 1`).
		Scan(&l.Manager, &l.Name, &accounts, &own, &backups, &code, &functions)
	switch {
	case errors.Is(err, sql.ErrNoRows):
		return s, nil
	case err != nil:
		return nil, err
	}
	if err := errors.Join(json.Unmarshal([]byte(accounts), &l.Accounts), json.Unmarshal([]byte(own), &l.Own),
		json.Unmarshal([]byte(backups), &l.Backups), json.Unmarshal([]byte(code), &l.Code), json.Unmarshal([]byte(functions), &l.Functions)); err != nil {
		return nil, err
	}
	s.lock = &l
	s.was = s.Effective()
	return s, nil
}

func (l *Lock) clone() *Lock {
	if l == nil {
		return nil
	}
	c := *l
	c.Accounts, c.Own = slices.Clone(l.Accounts), slices.Clone(l.Own)
	c.Backups, c.Functions = slices.Clone(l.Backups), slices.Clone(l.Functions)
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

// Lockable kilitlenebilen hesaplardır: yönetici olmayanlar ve "Birine ver" ile verilenler.
func (s *Service) Lockable() ([]parent.Account, error) {
	list, err := s.o.Accounts()
	if err != nil {
		return nil, err
	}
	return slices.DeleteFunc(list, func(a parent.Account) bool { return a.Admin && !s.Own(a.SID) }), nil
}

// ConsoleName ekrandaki hesabın adıdır; bulunamazsa boş.
func (s *Service) ConsoleName() string {
	sid, err := s.o.Console()
	list, lerr := s.o.Accounts()
	if err != nil || lerr != nil {
		return ""
	}
	if i := slices.IndexFunc(list, func(a parent.Account) bool { return a.SID == sid }); i >= 0 {
		return list[i].Name
	}
	return ""
}

// Own: hesap verilebiliyor; kilidi yalnız başkasındayken geçerlidir.
func (s *Service) Own(sid string) bool {
	own, _ := s.o.Handed(sid)
	return own
}

// Refresh ekrandaki hesap ya da onu kullanan değişmiş olabilir; kilit başladıysa ya da bittiyse Changed.
func (s *Service) Refresh() {
	now := s.Effective()
	s.mu.Lock()
	changed := s.was != now
	s.was = now
	s.mu.Unlock()
	if changed {
		s.changed()
	}
}

// Effective: kilit var ve ekrandaki hesap için geçerli. Ekranda kimse yoksa ya da hesap
// bulunamadıysa da geçerlidir.
func (s *Service) Effective() bool {
	l := s.Lock()
	if l == nil {
		return false
	}
	sid, err := s.o.Console()
	if err != nil {
		return true
	}
	if slices.Contains(l.Own, sid) {
		_, given := s.o.Handed(sid)
		return given
	}
	return slices.Contains(l.Accounts, sid)
}

// LockedBy, client (yerel kanalda boş) için kilit geçerliyse yöneticinin adını verir.
func (s *Service) LockedBy(client string) (name string, locked bool) {
	l := s.Lock()
	if l == nil || l.Manages(client) || !s.Effective() {
		return "", false
	}
	return l.Name, true
}

// Closed şu an kapalı işlevlerdir: kilit ekrandaki hesapta geçerli ve izin yok.
func (s *Service) Closed() []string {
	l := s.Lock()
	if l == nil || len(l.Functions) == 0 || !s.Effective() || s.Permitted() > 0 {
		return nil
	}
	if slices.Contains(l.Functions, App) {
		return Functions
	}
	return l.Functions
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
	for _, f := range l.Functions {
		if !slices.Contains(Functions, f) {
			return false, ErrFunctions
		}
	}
	l.Own = nil
	for _, sid := range l.Accounts {
		if s.Own(sid) {
			l.Own = append(l.Own, sid)
		}
	}
	s.mu.Lock()
	switch {
	case s.lock != nil && s.lock.Manages(l.Manager):
		next := s.lock.clone()
		next.Accounts, next.Own = l.Accounts, l.Own
		if l.Functions != nil {
			next.Functions = l.Functions
		}
		err = s.save(next)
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
		s.endPermit()
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// without manager'ı yönetenlerden çıkarır; kuran çıkarsa yerine ilk yedek geçer.
func (l *Lock) without(manager string) *Lock {
	c := l.clone()
	c.Backups = slices.DeleteFunc(c.Backups, func(m Manager) bool { return m.ID == manager })
	if c.Manager == manager {
		c.Manager = ""
		if len(c.Backups) > 0 {
			c.Manager, c.Name, c.Backups = c.Backups[0].ID, c.Backups[0].Name, c.Backups[1:]
		}
	}
	return c
}

// SetManager by adına m'yi yönetenlere ekler (on) ya da çıkarır. Son yönetici çıkarılamaz.
func (s *Service) SetManager(by string, m Manager, on bool) error {
	return s.edit(by, func(l *Lock) (*Lock, error) {
		switch {
		case on == l.Manages(m.ID):
			return l, nil
		case on && len(l.Backups) >= maxBackups, !on && len(l.Backups) == 0:
			return nil, ErrManager
		case on:
			c := l.clone()
			c.Backups = append(c.Backups, m)
			return c, nil
		}
		return l.without(m.ID), nil
	})
}

// NewCode yeni kurtarma kodu üretir; eskisi geçersiz olur. Kod yalnız burada görünür.
func (s *Service) NewCode(by string) (code string, err error) {
	n, err := rand.Int(rand.Reader, new(big.Int).Exp(big.NewInt(10), big.NewInt(codeDigits), nil))
	if err != nil {
		return "", err
	}
	code = fmt.Sprintf("%0*d", codeDigits, n)
	d, err := parent.NewDigest(code)
	if err != nil {
		return "", err
	}
	return code, s.edit(by, func(l *Lock) (*Lock, error) {
		c := l.clone()
		c.Code = &d
		return c, nil
	})
}

// CheckCode kurtarma kodunu doğrular; boşluk ve tire sayılmaz. Denemeleri saymak çağırana kalır.
func (s *Service) CheckCode(code string) error {
	l := s.Lock()
	if l == nil || l.Code == nil {
		return ErrNone
	}
	return l.Code.Check(strings.Map(func(r rune) rune {
		if r == ' ' || r == '-' {
			return -1
		}
		return r
	}, code))
}

// edit kilidi yöneten by adına f ile değiştirir.
func (s *Service) edit(by string, f func(*Lock) (*Lock, error)) error {
	s.mu.Lock()
	err := ErrNone
	if s.lock != nil {
		err = ErrOther
		if s.lock.Manages(by) {
			var next *Lock
			if next, err = f(s.lock); err == nil {
				err = s.save(next)
			}
		}
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// AskPermit bilgisayarın başındaki için izin ister; first: yeni istek.
func (s *Service) AskPermit() (first bool, err error) {
	if !s.Effective() {
		return false, ErrNone
	}
	s.mu.Lock()
	switch {
	case !s.denied.IsZero() && time.Since(s.denied) < askPause:
		err = ErrSoon
	case !s.asking():
		s.asked, first = time.Now(), true
	}
	s.mu.Unlock()
	if first {
		s.changed()
	}
	return first, err
}

func (s *Service) asking() bool { return !s.asked.IsZero() && time.Since(s.asked) < RequestTTL }

// Asking: yanıtlanmamış izin isteği var.
func (s *Service) Asking() bool { s.mu.Lock(); defer s.mu.Unlock(); return s.asking() }

// Permit by adına izin verir ya da isteği reddeder; süren izni de bitirir.
func (s *Service) Permit(by string, allow bool) error {
	sid, serr := s.o.Console()
	effective := s.Effective()
	s.mu.Lock()
	var err error
	switch {
	case s.lock == nil:
		err = ErrNone
	case !s.lock.Manages(by):
		err = ErrOther
	case !allow:
		if s.asking() {
			s.denied = time.Now()
		}
		s.endPermit()
	case serr != nil || !effective:
		err = ErrNone // ekranda kilitli hesap yok
	default:
		s.endPermit()
		s.permit, s.permitSID = time.Now().Add(PermitTime), sid
		s.permitTimer = time.AfterFunc(PermitTime, func() {
			s.mu.Lock()
			if !time.Now().Before(s.permit) { // bu arada yenisi verilmiş olabilir
				s.endPermit()
			}
			s.mu.Unlock()
			s.changed()
		})
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// endPermit izni ve isteği siler; s.mu altında çağrılır.
func (s *Service) endPermit() {
	s.asked, s.permit, s.permitSID = time.Time{}, time.Time{}, ""
	if s.permitTimer != nil {
		s.permitTimer.Stop()
		s.permitTimer = nil
	}
}

// Permitted iznin kalan süresidir; izin yoksa ya da ekranda başka hesap varsa 0.
func (s *Service) Permitted() time.Duration {
	s.mu.Lock()
	left, sid := time.Until(s.permit), s.permitSID
	s.mu.Unlock()
	if left <= 0 {
		return 0
	}
	if now, err := s.o.Console(); err != nil || now != sid {
		return 0
	}
	return left
}

// Forget eşleşmesi kaldırılan kumandanın yöneticiliğini ve isteğini siler. Kilit kalır; onu ebeveyn
// parolası açar, yedek yönetici yoksa başka bir kumanda yeniden onayla üstlenebilir.
func (s *Service) Forget(manager string) error {
	s.Cancel(manager)
	s.mu.Lock()
	var err error
	mine := s.lock != nil && s.lock.Manages(manager)
	if mine {
		err = s.save(s.lock.without(manager))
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
	own, err := json.Marshal(append([]string{}, l.Own...))
	if err != nil {
		return err
	}
	backups, err := json.Marshal(append([]Manager{}, l.Backups...))
	if err != nil {
		return err
	}
	code, err := json.Marshal(l.Code)
	if err != nil {
		return err
	}
	functions, err := json.Marshal(append([]string{}, l.Functions...))
	if err != nil {
		return err
	}
	if _, err := s.o.DB.Exec(`INSERT INTO device_lock (id, manager, name, accounts, own, backups, code, functions) VALUES (1, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT (id) DO UPDATE SET manager = excluded.manager, name = excluded.name, accounts = excluded.accounts, own = excluded.own,
		backups = excluded.backups, code = excluded.code, functions = excluded.functions`,
		l.Manager, l.Name, string(accounts), string(own), string(backups), string(code), string(functions)); err != nil {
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
