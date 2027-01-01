// Package parent, ebeveyn parolasını ve telefonların onay anahtarlarını saklar (ADR-0070, ADR-0076,
// ADR-0099). Dijital denge ve Güvenlik ağı eklentileri parolayı buradan doğrulatır; ikisi de kurulu
// olmasa da çalışır. Parolanın kendisi hiçbir yerde saklanmaz.
package parent

import (
	"crypto/pbkdf2"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"errors"
	"slices"
	"sync"
	"time"
	"unicode/utf8"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
)

const (
	parentMin = 4
	parentMax = 128
	// kdfRounds, OWASP'ın PBKDF2-HMAC-SHA256 için önerdiği sayıdır.
	kdfRounds = 600_000
)

var (
	// ErrInvalid: yeni parola kurala uymuyor ya da istek eksik.
	ErrInvalid = errors.New("parent: geçersiz parola isteği")
	// ErrResetRemote: sıfırlama yalnız eşleşmiş telefondan yapılabilir.
	ErrResetRemote = errors.New("parent: sıfırlama yalnız telefondan")
	// ErrNoPhone: eşleşmiş telefon yokken sıfırlama telefona bırakılamaz.
	ErrNoPhone = errors.New("parent: eşleşmiş telefon yok")

	errWrong = errors.New("parent: parola yanlış")
)

// Account bir Windows hesabıdır.
type Account struct {
	SID, Name string // Name: "ALAN\kullanıcı"
	Admin     bool
}

// Limits, dijital dengenin hesaplara koyduğu sınırlardır.
type Limits interface {
	// Limited: hesabın süre sınırı ya da çocuk profili var.
	Limited(sid string) bool
	Shared(sid string) bool
	// NeedsOpener: ortak hesap var ya da kapatmak parola istiyor; karartılan ekranda
	// doğrulanabilecek bir parola hep olmalı.
	NeedsOpener() bool
	// Name hesabın son bilinen adıdır.
	Name(sid string) string
}

// Options hizmetin bağımlılıklarıdır.
type Options struct {
	DB *db.DB
	// Try yanlış denemeleri sayar (authz.Manager.Try).
	Try func(key string, verify func() error) error
	// Windows bir yönetici hesabını doğrular ve SID'ini döner (authz.LogonAdmin).
	Windows  func(account, password string) (sid string, err error)
	Accounts func() ([]Account, error)
	// Paired: eşleşmiş telefon var; nil ise var sayılır.
	Paired func() bool
	Limits Limits
	// Changed parola ya da ekranı açan hesap değişince çağrılır; nil olabilir.
	Changed func()
}

// Service ebeveyn parolasıdır.
type Service struct {
	o      Options
	rounds int

	mu       sync.Mutex
	secret   secret
	revision int64
}

// secret, ebeveyn parolasının özeti ve ekranı açan Windows hesabıdır.
type secret struct {
	opener string // yönetici hesabın SID'i; ebeveyn parolası yokken ekranı o açar
	Digest
	// resetRemote: Windows parolasıyla sıfırlama yalnız eşleşmiş telefondan.
	resetRemote bool
}

// Open parolayı okur.
func Open(o Options) (*Service, error) {
	if err := o.DB.Migrate("balance", schema...); err != nil {
		return nil, err
	}
	if err := o.DB.Migrate("approve", keySchema); err != nil {
		return nil, err
	}
	s := &Service{o: o, rounds: kdfRounds, revision: time.Now().UnixMilli()}
	err := o.DB.QueryRow(`SELECT opener, salt, hash, rounds, reset_remote FROM balance_parent WHERE id = 1`).
		Scan(&s.secret.opener, &s.secret.Salt, &s.secret.Hash, &s.secret.Rounds, &s.secret.resetRemote)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}
	return s, nil
}

// Digest bir parolanın ya da kodun yavaş özetidir.
type Digest struct {
	Salt, Hash []byte
	Rounds     int
}

// NewDigest parolayı özetler.
func NewDigest(password string) (d Digest, err error) { return d, d.put(password, kdfRounds) }

func (p Digest) set() bool { return len(p.Hash) > 0 }

// Check parola özete uymuyorsa hata döner.
func (p Digest) Check(password string) error {
	if !p.set() || password == "" || len(password) > 4*parentMax {
		return errWrong
	}
	h, err := pbkdf2.Key(sha256.New, password, p.Salt, p.Rounds, len(p.Hash))
	if err != nil {
		return err
	}
	if subtle.ConstantTimeCompare(h, p.Hash) != 1 {
		return errWrong
	}
	return nil
}

func (p *Digest) put(password string, rounds int) error {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		return err
	}
	h, err := pbkdf2.Key(sha256.New, password, salt, rounds, 32)
	if err != nil {
		return err
	}
	p.Salt, p.Hash, p.Rounds = salt, h, rounds
	return nil
}

// State, ayarlarda görünendir.
type State struct {
	Set         bool
	Account     string // ebeveyn parolası yokken ekranı açan Windows hesabı
	ResetRemote bool
	// Revision parola her değiştiğinde değişir.
	Revision int64
}

// State ebeveyn parolasının durumudur.
func (s *Service) State() State {
	list, _ := s.o.Accounts()
	s.mu.Lock()
	defer s.mu.Unlock()
	return State{Set: s.secret.set(), Account: s.nameOf(s.secret.opener, list), ResetRemote: s.remoteReset(), Revision: s.revision}
}

// remoteReset: sıfırlama yalnız telefondan. Eşleşmiş telefon kalmadıysa geçersizdir; yoksa parolasını
// unutan ebeveyn dışarıda kalırdı. s.mu altında çağrılır.
func (s *Service) remoteReset() bool {
	return s.secret.resetRemote && (s.o.Paired == nil || s.o.Paired())
}

// Set: ebeveyn parolası konmuş.
func (s *Service) Set() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.secret.set()
}

// Check ebeveyn parolasını doğrular; denemeleri saymak çağırana kalır.
func (s *Service) Check(password string) error {
	s.mu.Lock()
	p := s.secret
	s.mu.Unlock()
	return p.Check(password)
}

// nameOf hesabın bugünkü adıdır; bilgisayarda yoksa son bilinen.
func (s *Service) nameOf(sid string, list []Account) string {
	if sid == "" {
		return ""
	}
	if i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid }); i >= 0 {
		return list[i].Name
	}
	return s.o.Limits.Name(sid)
}

// canAdmin: hesap Windows parolasıyla yetki verebilir: sınırı yok ya da ortak hesap.
func (s *Service) canAdmin(sid string) bool {
	return !s.o.Limits.Limited(sid) || s.o.Limits.Shared(sid)
}

func (s *Service) try(key string, verify func() error) error {
	if s.o.Try == nil {
		return authz.ErrAuditUnavailable
	}
	return s.o.Try(key, verify)
}

// windows bir Windows yönetici hesabını doğrular ve SID'ini döner. Sınırlı ve ortak olmayan hesap
// uygun değildir.
func (s *Service) windows(key, account, password string) (sid string, err error) {
	if account == "" {
		return "", authz.ErrPasswordRequired
	}
	if s.o.Windows == nil {
		return "", authz.ErrAuditUnavailable
	}
	err = s.try(key, func() error {
		var err error
		if sid, err = s.o.Windows(account, password); err != nil {
			return err
		}
		if !s.canAdmin(sid) {
			return authz.ErrNotAdmin
		}
		return nil
	})
	return sid, err
}

// Prove ebeveyn parolasını, konmamışsa account Windows yöneticisinin parolasını doğrular. Yetki
// oturumu açmaz; tek bir işlemin kanıtıdır.
func (s *Service) Prove(key, account, password string) error {
	_, err := s.ProveGrant(key, account, password)
	return err
}

// ProveGrant, Prove gibidir; doğrulanan kanıtı da döner.
func (s *Service) ProveGrant(key, account, password string) (authz.Grant, error) {
	if password == "" {
		return authz.Grant{}, authz.ErrPasswordRequired
	}
	sid, err := s.prove(key, account, password)
	switch {
	case err != nil:
		return authz.Grant{}, err
	case sid == "":
		return authz.Grant{Grade: authz.GradeParent}, nil
	}
	return authz.Grant{Grade: authz.GradeAdmin, Who: sid}, nil
}

func (s *Service) prove(key, account, password string) (opener string, err error) {
	if s.Set() {
		if password == "" {
			return "", authz.ErrPasswordRequired
		}
		return "", s.try(key, func() error { return s.Check(password) })
	}
	return s.windows(key, account, password)
}

// ProveShare bir hesap ortak yapılırken ya da kapatma şifresi açılırken karartılan ekranda sorulacak
// parolayı bir kez doğrular; ebeveyn parolası yoksa ekranda bundan sonra bu Windows hesabınınki sorulur.
func (s *Service) ProveShare(key, account, password string) error {
	opener, err := s.prove(key, account, password)
	if err != nil || opener == "" {
		return err
	}
	s.mu.Lock()
	p := s.secret
	p.opener = opener
	err = s.save(p)
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// VerifyScreen karartılan ekranda yazılan parolayı doğrular: ebeveyn parolası, konmamışsa ekranı
// açan Windows hesabınınki.
func (s *Service) VerifyScreen(key, password string) error {
	set, account := false, ""
	if set = s.Set(); !set {
		account = s.State().Account
	}
	return s.try(key, func() error {
		if set {
			return s.Check(password)
		}
		if account == "" || s.o.Windows == nil {
			return authz.ErrNotAdmin
		}
		_, err := s.o.Windows(account, password)
		return err
	})
}

// Change ebeveyn parolasındaki değişikliktir.
type Change struct {
	// New nil ise parola değişmez, boş ise kaldırılır.
	New *string
	// Current bugünkü ebeveyn parolasıdır. Boşsa Account ve Password ile bir Windows yöneticisi
	// istenir: ilk kez koyarken ya da unutulunca.
	Current, Account, Password string
	ResetRemote                *bool
	// Remote: istek eşleşmiş bir telefondan. Admin: Yönetici Modu açık.
	Remote, Admin bool
	// Client isteği yapan kumandadır; bilgisayarda boş.
	Client string
}

// SetParent ebeveyn parolasını koyar, değiştirir ya da kaldırır. reset: bugünkü parola
// bilinmeden, Windows yöneticisiyle değişti.
func (s *Service) SetParent(key string, c Change) (reset bool, err error) {
	if c.New != nil && *c.New != "" {
		if n := utf8.RuneCountInString(*c.New); n < parentMin || n > parentMax || !utf8.ValidString(*c.New) {
			return false, ErrInvalid
		}
	}
	s.mu.Lock()
	set, remoteOnly := s.secret.set(), s.remoteReset()
	s.mu.Unlock()
	if !set && (c.New == nil || *c.New == "") || c.New == nil && c.ResetRemote == nil {
		return false, ErrInvalid
	}
	if c.ResetRemote != nil && *c.ResetRemote && s.o.Paired != nil && !s.o.Paired() {
		return false, ErrNoPhone
	}
	opener := ""
	switch {
	case set && c.Current != "":
		err = s.try(key, func() error { return s.Check(c.Current) })
	case set && remoteOnly && !c.Remote:
		return false, ErrResetRemote
	case set && c.Account == "":
		return false, authz.ErrPasswordRequired
	default:
		reset = set
		opener, err = s.windows(key, c.Account, c.Password)
		if !set && c.Admin && errors.Is(err, authz.ErrBlank) { // Windows parolası olmayan bilgisayar
			opener, err = "", nil
		}
	}
	if err != nil {
		return false, err
	}
	list, err := s.o.Accounts()
	if err != nil {
		return false, err
	}
	var fresh secret
	switch {
	case c.New == nil:
	case *c.New != "":
		if err := fresh.put(*c.New, s.rounds); err != nil {
			return false, err
		}
	default:
		if opener, err = s.openerFor(opener, list); err != nil {
			return false, err
		}
	}
	s.mu.Lock()
	p := s.secret
	if opener != "" {
		p.opener = opener
	}
	if c.New != nil {
		p.Salt, p.Hash, p.Rounds = fresh.Salt, fresh.Hash, fresh.Rounds
	}
	if c.ResetRemote != nil {
		p.resetRemote = *c.ResetRemote
	}
	if !p.set() {
		p.resetRemote = false
	}
	if err = s.save(p); err == nil {
		s.revision++ // eski parolayla açılmış seçim ekranı kapansın
		if c.New != nil {
			err = s.reproveKeys(c.Client, p.set())
		}
	}
	s.mu.Unlock()
	if err != nil {
		return false, err
	}
	s.changed()
	return reset, nil
}

func (s *Service) changed() {
	if s.o.Changed != nil {
		s.o.Changed()
	}
}

// openerFor, ebeveyn parolası kalkınca karartılan ekranda parolası sorulacak Windows yöneticisini seçer.
// Parolası olan yönetici yoksa ErrBlank: ekranı kimse açamazdı.
func (s *Service) openerFor(first string, list []Account) (string, error) {
	if !s.o.Limits.NeedsOpener() {
		return first, nil
	}
	s.mu.Lock()
	try := []string{first, s.secret.opener}
	s.mu.Unlock()
	for _, x := range list {
		if x.Admin && s.canAdmin(x.SID) {
			try = append(try, x.SID)
		}
	}
	for _, sid := range try {
		i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid && x.Admin })
		if i < 0 || s.o.Windows == nil {
			continue
		}
		if _, err := s.o.Windows(list[i].Name, ""); !errors.Is(err, authz.ErrBlank) {
			return sid, nil
		}
	}
	return "", authz.ErrBlank
}

// save s.mu altında çağrılır.
func (s *Service) save(p secret) error {
	_, err := s.o.DB.Exec(`INSERT INTO balance_parent (id, opener, salt, hash, rounds, reset_remote) VALUES (1, ?, ?, ?, ?, ?)
		ON CONFLICT (id) DO UPDATE SET opener = excluded.opener, salt = excluded.Salt, hash = excluded.Hash, rounds = excluded.Rounds, reset_remote = excluded.reset_remote`,
		p.opener, p.Salt, p.Hash, p.Rounds, p.resetRemote)
	if err == nil {
		s.secret = p
	}
	return err
}
