package authz

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/db"
)

const (
	MaxPasswordAttempts = 5
	LockoutDuration     = 5 * time.Minute
	DefaultIdle         = 10 * time.Minute
	// ReconnectGrace: kopan kumanda bu sürede dönmezse Yönetici Modu kapanır.
	ReconnectGrace = 60 * time.Second
)

// Kapanma nedenleri (`elevation.changed`).
const (
	ReasonBegun        = "begun"
	ReasonIdle         = "idle"
	ReasonEnded        = "ended"
	ReasonDisconnected = "disconnected"
	ReasonRevoked      = "revoked"
	ReasonUserChanged  = "user_changed"
	ReasonLimited      = "limited" // süre sınırı kondu; yönetici hesabıyla yeniden açılmalı
	ReasonLocked       = "locked"  // ayarlar kilitlendi; ebeveyn parolasıyla yeniden açılmalı
)

// Sunucu bu hataları protokol kodlarına eşler (protocol/README.md §5.18).
var (
	ErrAdminRequired    = errors.New("authz: Yönetici Modu gerekli")
	ErrAuditUnavailable = errors.New("authz: denetim günlüğü yazılamıyor")
	ErrPasswordRequired = errors.New("authz: parola gerekli")
	ErrRejected         = errors.New("authz: bilgisayarda reddedildi")
	ErrPromptTimeout    = errors.New("authz: bilgisayarda yanıt verilmedi")
	ErrNoSession        = errors.New("authz: kullanıcı oturumu yok")
	ErrBusy             = errors.New("authz: onay isteği zaten sürüyor")
	ErrDisconnected     = errors.New("authz: bağlantı kapandı")
	// ErrAccountRequired: süre sınırı olan bilgisayarda Windows yönetici hesabının adı ve parolası istenir (ADR-0068).
	ErrAccountRequired = errors.New("authz: yönetici hesabı gerekli")
	// ErrLocked: ayarlar kilitli; yalnız ebeveyn parolası açar (ADR-0105).
	ErrLocked = errors.New("authz: ayarlar kilitli")
	// ErrNotAdmin: parola doğru ama hesap Windows yöneticisi değil ya da kendisi sınırlı.
	ErrNotAdmin = errors.New("authz: hesap uygun değil")
	// ErrBlank: Windows hesabının parolası yok; parola yerine geçemez (ADR-0070).
	ErrBlank = errors.New("authz: hesabın parolası yok")
	// ErrSignature: telefonun imzası tutmadı ya da anahtarı bu iş için yetmiyor (ADR-0114).
	ErrSignature = errors.New("authz: imza geçersiz")
)

// BadPasswordError: parola yanlış; Remaining kilide kadar kalan deneme.
type BadPasswordError struct{ Remaining int }

func (e *BadPasswordError) Error() string {
	return fmt.Sprintf("authz: parola yanlış (kalan deneme %d)", e.Remaining)
}

// LockedOutError: çok fazla yanlış deneme; RetryAfter sonra yeniden denenebilir.
type LockedOutError struct{ RetryAfter time.Duration }

func (e *LockedOutError) Error() string {
	return fmt.Sprintf("authz: kilitli (%s sonra)", e.RetryAfter)
}

// Verifier, Windows parolasını doğrular (LogonUserW). Hata parolayı içerebilir; günlüğe ya
// da kumandaya geçirilmez.
type Verifier interface {
	Verify(domainUser, password string) error
}

// AdminVerifier, bir Windows yönetici hesabını doğrular. Parola doğru ama hesap uygun
// değilse ErrNotAdmin döner; başka hatası Verifier'ınki gibi dışarı verilmez.
type AdminVerifier interface {
	VerifyAdmin(account, password string) (sid string, err error)
}

// Subject, yetki isteyendir.
type Subject struct {
	ID   string // oturumun sahibi: kumandanın kimliği ya da yerel bağlantı
	Name string // günlükte ve onay sorusunda görünen ad
	// LockKey, yanlış denemelerin sayıldığı anahtardır; boşsa ID.
	LockKey string
	// Local: yerel yönetim kanalı; yetki bağlantıyla biter.
	Local bool
}

// Key, yanlış denemelerin sayacıdır.
func (s Subject) Key() string {
	if s.LockKey != "" {
		return s.LockKey
	}
	return s.ID
}

// Status, bir öznenin Yönetici Modu durumudur.
type Status struct {
	Active    bool
	Idle      time.Duration // seçili boşta kalma süresi
	Remaining time.Duration
}

// Notice: yönetici hesabı neden isteniyor (6.6.2). Yalnız adlar vardır; süre ve kullanım yazılmaz
// (ADR-0074 kural 3).
type Notice struct {
	User        string   // ekrandaki hesap; kimse yoksa boş
	UserLimited bool     // sınır ekrandaki hesapta da var
	Limited     []string // sınırı olan hesaplar
	Admins      []string // onay verebilecek Windows yöneticileri
}

// Options, yöneticinin bağımlılıklarıdır.
type Options struct {
	DB    *db.DB // nil ya da şema hatası: Yönetici Modu açılamaz
	Audit *audit.Log
	Log   *slog.Logger

	Method   func() string        // "password" | "prompt"; nil → "password"
	Idle     func() time.Duration // bilgisayardaki süre; nil → DefaultIdle
	Strict   func() bool          // sıkı mod (ADR-0065); nil → kapalı
	Verifier Verifier
	// NeedAccount: ekrandaki kullanıcıyla (kimse yoksa boş) kendi parolası ve onay sorusu yetmez,
	// yönetici hesabı istenir; nil → hiçbir zaman.
	NeedAccount func(consoleUser string) bool
	Admins      AdminVerifier
	// Notice, NeedAccount istediğinde onay penceresinde yazılacaklardır; nil → yok.
	Notice func(consoleUser string) Notice
	// Parent ebeveyn parolasını doğrular; ParentSet konmuş mu. Yönetici hesabı istenirken onun
	// yerine geçer (ADR-0070). nil → yok.
	Parent    func(password string) error
	ParentSet func() bool
	// LockedBy: ayarlar bu özneye kilitli; by kilidi yönetenin adı. Yönetici Modu'nu o zaman yalnız
	// ebeveyn parolası açar (ADR-0105). nil → kilit yok.
	LockedBy func(subject string) (by string, locked bool)
	// Permitted: kilidi yöneten özneye süreli izin verdi; Yönetici Modu izin boyunca parolasız açılır.
	// nil → izin yok.
	Permitted func(subject string) bool
	// Key öznenin kayıtlı onay anahtarının bugün geçen kanıtıdır; anahtar yoksa ya da onu tanıtan hesap
	// artık uygun değilse boştur (ADR-0114). nil → parmak iziyle açılmaz.
	Key         func(subject string) Grant
	ConsoleUser func() (string, error)                         // `ALAN\kullanıcı`; kimse yoksa ErrNoSession
	Confirm     func(ctx context.Context, viewer string) error // bilgisayardaki onay sorusu
	Now         func() time.Time                               // monoton okuma taşımalı
	Grace       time.Duration                                  // 0 → ReconnectGrace
	Changed     func(id string, st Status, reason string)      // kilit dışında, sırayla çağrılır
}

type session struct {
	subject Subject
	idle    time.Duration
	last    time.Time // son gerçek dokunuş
	user    string    // açıldığında oturumda olan Windows kullanıcısı
	admin   bool      // yönetici hesabıyla açıldı
	via     string    // onay yöntemi
	grant   Grant     // onu açan parola ya da anahtar
	timer   *time.Timer
}

type lockout struct {
	fails int
	until time.Time
}

// Manager, Yönetici Modu oturumlarını tutar.
type Manager struct {
	o Options

	mu       sync.Mutex
	sessions map[string]*session
	locks    map[string]*lockout
	busy     map[string]bool // süren onay (LockKey)
	conns    map[string]int
	grace    map[string]*time.Timer
	prompts  int
	events   chan func()
}

const lockSchema = `CREATE TABLE elevation_lockouts (
	key TEXT PRIMARY KEY,
	fails INTEGER NOT NULL,
	locked_until INTEGER NOT NULL
)`

// NewManager yöneticiyi kurar. Kilit tablosu açılamazsa hata döner; Yönetici Modu kapalı kalır.
func NewManager(o Options) (*Manager, error) {
	if o.Log == nil {
		o.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	if o.Now == nil {
		o.Now = time.Now
	}
	if o.Grace <= 0 {
		o.Grace = ReconnectGrace
	}
	m := &Manager{o: o, sessions: map[string]*session{}, locks: map[string]*lockout{},
		busy: map[string]bool{}, conns: map[string]int{}, grace: map[string]*time.Timer{}}
	if o.DB == nil {
		return m, nil
	}
	if err := o.DB.Migrate("authz", lockSchema); err != nil {
		m.o.DB = nil
		return m, err
	}
	return m, nil
}

// SetChanged bildirimi sonradan bağlar; sunucu yöneticiden sonra kurulur. Oturum açılmadan
// önce çağrılmalıdır.
func (m *Manager) SetChanged(f func(id string, st Status, reason string)) {
	m.mu.Lock()
	m.o.Changed = f
	m.mu.Unlock()
}

func (m *Manager) method() string {
	if m.o.Method == nil {
		return "password"
	}
	return m.o.Method()
}

// Method, geçerli onay yöntemidir.
func (m *Manager) Method() string { return m.method() }

func (m *Manager) maxIdle() time.Duration {
	if m.o.Idle != nil {
		if d := m.o.Idle(); d > 0 {
			return d
		}
	}
	return DefaultIdle
}

// Prompting: bilgisayarda onay sorusu açık; uzaktan giriş iletilmemeli.
func (m *Manager) Prompting() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.prompts > 0
}

// Begin Yönetici Modu'nu açar. idle sıfırdan büyükse bilgisayardaki süreyi yalnız kısaltır.
func (m *Manager) Begin(ctx context.Context, s Subject, password *string, idle time.Duration) (Status, error) {
	return m.BeginAs(ctx, s, "", password, idle)
}

// AccountRequired: Yönetici Modu yalnız bir Windows yönetici hesabının adı ve parolasıyla açılır.
func (m *Manager) AccountRequired() bool {
	if m.o.NeedAccount == nil {
		return false
	}
	user, err := m.consoleUser()
	if err != nil {
		user = ""
	}
	return m.o.NeedAccount(user)
}

// Notice, AccountRequired iken onay penceresinde yazılacaklardır.
func (m *Manager) Notice() Notice {
	if m.o.Notice == nil {
		return Notice{}
	}
	user, err := m.consoleUser()
	if err != nil {
		user = ""
	}
	return m.o.Notice(user)
}

// LockedBy: ayarlar id'ye kilitliyse yöneten cihazın adı.
func (m *Manager) LockedBy(id string) (by string, locked bool) {
	if m.o.LockedBy == nil {
		return "", false
	}
	return m.o.LockedBy(id)
}

// Permitted: ayarlar kilitli ama id'ye süreli izin var.
func (m *Manager) Permitted(id string) bool {
	if m.o.Permitted == nil || !m.o.Permitted(id) {
		return false
	}
	_, locked := m.LockedBy(id)
	return locked
}

// ByParent: id'nin açık yetkisi ebeveyn parolasıyla alındı.
func (m *Manager) ByParent(id string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	s := m.live(id)
	return s != nil && s.via == "parent"
}

// ParentAccepted: yönetici hesabı istenirken ebeveyn parolası da yeter.
func (m *Manager) ParentAccepted() bool { return m.parentSet() && m.AccountRequired() }

func (m *Manager) parentSet() bool {
	return m.o.Parent != nil && m.o.ParentSet != nil && m.o.ParentSet()
}

// BeginAs, account doluysa yetkiyi o Windows yönetici hesabıyla açar.
func (m *Manager) BeginAs(ctx context.Context, s Subject, account string, password *string, idle time.Duration) (Status, error) {
	return m.begin(ctx, s, account, password, nil, idle)
}

// begin: verify doluysa parola yerine telefonun imzası doğrulanır.
func (m *Manager) begin(ctx context.Context, s Subject, account string, password *string, verify func() error, idle time.Duration) (Status, error) {
	limit := m.maxIdle()
	if idle > 0 && idle < limit {
		limit = idle
	}
	m.mu.Lock()
	if cur := m.live(s.ID); cur != nil {
		cur.idle, cur.last = limit, m.o.Now()
		m.arm(cur)
		st := m.status(cur)
		m.mu.Unlock()
		return st, nil
	}
	if m.conns[s.ID] == 0 {
		m.mu.Unlock()
		return Status{}, ErrDisconnected
	}
	if m.busy[s.Key()] {
		m.mu.Unlock()
		return Status{}, ErrBusy
	}
	m.busy[s.Key()] = true
	m.mu.Unlock()
	defer func() {
		m.mu.Lock()
		delete(m.busy, s.Key())
		m.mu.Unlock()
	}()

	method := m.method()
	admin := account != "" || m.AccountRequired()
	if admin {
		method = "account"
		if account == "" && m.parentSet() {
			method = "parent"
		}
	}
	_, locked := m.LockedBy(s.ID)
	if locked {
		admin, method = true, "parent"
		if account == "" && (password == nil || *password == "") && m.Permitted(s.ID) {
			method = "permit"
		}
	}
	var user string
	var grant Grant
	var err error
	switch {
	case verify != nil:
		method = "key"
		if user, grant, err = m.approveKey(s, verify); err == nil {
			admin = grant.Grade >= GradeAdmin
		}
	case locked && account != "":
		err = ErrLocked
	default:
		user, grant, err = m.approve(ctx, s, method, account, password)
	}
	if _, now := m.LockedBy(s.ID); err == nil && now && grant.Grade != GradeParent && !(method == "permit" && m.Permitted(s.ID)) { // onay sürerken kilitlendi
		err = ErrLocked
	}
	if err == nil && !admin && m.AccountRequired() { // onay sürerken sınır kondu
		err = ErrAccountRequired
	}
	if err != nil {
		m.o.Log.Info("Yönetici Modu açılmadı", "method", method, "client", s.Name, "result", resultOf(err))
		if werr := m.write(ctx, s, "elevation.begin", audit.ResultDenied, resultOf(err)); werr != nil {
			m.o.Log.Error("denetim günlüğü yazılamadı", "err", werr)
		}
		return Status{}, err
	}
	if err := m.write(ctx, s, "elevation.begin", audit.ResultAllowed, method); err != nil {
		return Status{}, err
	}
	m.mu.Lock()
	if m.conns[s.ID] == 0 || ctx.Err() != nil { // onay sürerken bağlantı kapandı ya da iptal edildi
		m.mu.Unlock()
		return Status{}, ErrDisconnected
	}
	n := &session{subject: s, idle: limit, last: m.o.Now(), user: user, admin: admin, via: method, grant: grant}
	m.sessions[s.ID] = n
	m.arm(n)
	st := m.status(n)
	m.notify(s.ID, st, ReasonBegun)
	m.mu.Unlock()
	m.o.Log.Info("Yönetici Modu açıldı", "method", method, "client", s.Name, "idle", limit)
	return st, nil
}

func (m *Manager) approve(ctx context.Context, s Subject, method, account string, password *string) (string, Grant, error) {
	if m.o.DB == nil || m.o.Audit == nil {
		return "", Grant{}, ErrAuditUnavailable
	}
	if method == "permit" {
		user, _ := m.consoleUser()
		return user, Grant{}, nil
	}
	if method == "prompt" {
		if m.o.Confirm == nil {
			return "", Grant{}, ErrNoSession
		}
		m.mu.Lock()
		m.prompts++
		m.mu.Unlock()
		defer func() {
			m.mu.Lock()
			m.prompts--
			m.mu.Unlock()
		}()
		if err := m.o.Confirm(ctx, s.Name); err != nil {
			return "", Grant{}, err
		}
		user, _ := m.consoleUser()
		return user, Grant{}, nil
	}
	if method == "account" && (account == "" || password == nil || *password == "") {
		return "", Grant{}, ErrAccountRequired
	}
	if password == nil || *password == "" {
		return "", Grant{}, ErrPasswordRequired
	}
	if method == "account" || method == "parent" { // oturum açma ekranındayken de açılabilir
		if method == "account" && m.o.Admins == nil {
			return "", Grant{}, errors.New("authz: parola doğrulama yok")
		}
		user, _ := m.consoleUser()
		g := Grant{Grade: GradeParent}
		err := m.Try(s.Key(), func() (err error) {
			if method == "parent" {
				return m.o.Parent(*password)
			}
			g.Grade = GradeAdmin
			g.Who, err = m.o.Admins.VerifyAdmin(account, *password)
			return err
		})
		return user, g, err
	}
	if err := m.checkLock(s.Key()); err != nil {
		return "", Grant{}, err
	}
	if m.o.Verifier == nil {
		return "", Grant{}, errors.New("authz: parola doğrulama yok")
	}
	user, err := m.consoleUser()
	if err != nil {
		m.o.Log.Warn("oturum kullanıcısı bulunamadı", "err", err)
		return "", Grant{}, ErrNoSession
	}
	// Deneme önce yazılır: doğrulama sürerken hizmet durdurulsa da sayılmış olur.
	rem, err := m.countFail(s.Key())
	if err != nil {
		return "", Grant{}, err
	}
	if m.o.Verifier.Verify(user, *password) != nil { // hatası parolayı içerebilir: atılır
		return "", Grant{}, &BadPasswordError{Remaining: rem}
	}
	return user, Grant{Grade: GradeUser, Who: user}, m.clearLock(s.Key())
}

// Try, verify'ı key'in yanlış deneme sayacıyla çalıştırır: BadPasswordError, LockedOutError,
// ErrNotAdmin ya da ErrBlank döner. Sayaç ebeveyn parolası için de budur (ADR-0070).
func (m *Manager) Try(key string, verify func() error) error {
	if m.o.DB == nil {
		return ErrAuditUnavailable
	}
	if err := m.checkLock(key); err != nil {
		return err
	}
	// Deneme önce yazılır: doğrulama sürerken hizmet durdurulsa da sayılmış olur.
	rem, err := m.countFail(key)
	if err != nil {
		return err
	}
	switch err := verify(); {
	case err == nil:
		return m.clearLock(key)
	case errors.Is(err, ErrNotAdmin):
		return ErrNotAdmin
	case errors.Is(err, ErrBlank):
		return ErrBlank
	default: // hatası parolayı içerebilir: atılır
		return &BadPasswordError{Remaining: rem}
	}
}

func (m *Manager) consoleUser() (string, error) {
	if m.o.ConsoleUser == nil {
		return "", ErrNoSession
	}
	return m.o.ConsoleUser()
}

// lockOf kilidi bellekten, yoksa veritabanından okur. Kalan süre, saat geri alınmış olsa da
// LockoutDuration'ı aşmaz. m.mu tutulurken çağrılır.
func (m *Manager) lockOf(key string) (*lockout, error) {
	if l := m.locks[key]; l != nil {
		return l, nil
	}
	var fails int
	var until int64
	err := m.o.DB.QueryRow(`SELECT fails, locked_until FROM elevation_lockouts WHERE key = ?`, key).Scan(&fails, &until)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return nil, fmt.Errorf("%w: %v", ErrAuditUnavailable, err)
	}
	l := &lockout{fails: fails}
	if until > 0 {
		now := m.o.Now()
		l.until = now.Add(min(time.Duration(until-now.UnixMilli())*time.Millisecond, LockoutDuration))
	}
	m.locks[key] = l
	return l, nil
}

func (m *Manager) saveLock(key string, l *lockout) error {
	var until int64
	if !l.until.IsZero() {
		until = l.until.UnixMilli()
	}
	if _, err := m.o.DB.Exec(`INSERT INTO elevation_lockouts (key, fails, locked_until) VALUES (?, ?, ?)
		ON CONFLICT (key) DO UPDATE SET fails = excluded.fails, locked_until = excluded.locked_until`, key, l.fails, until); err != nil {
		return fmt.Errorf("%w: %v", ErrAuditUnavailable, err)
	}
	return nil
}

func (m *Manager) checkLock(key string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	l, err := m.lockOf(key)
	if err != nil {
		return err
	}
	if l.until.IsZero() {
		return nil
	}
	if left := l.until.Sub(m.o.Now()); left > 0 {
		return &LockedOutError{RetryAfter: left}
	}
	*l = lockout{} // kilit bitti: sayaç baştan
	return m.saveLock(key, l)
}

func (m *Manager) countFail(key string) (remaining int, err error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	l, err := m.lockOf(key)
	if err != nil {
		return 0, err
	}
	l.fails++
	if l.fails >= MaxPasswordAttempts {
		l.until = m.o.Now().Add(LockoutDuration)
	}
	return max(MaxPasswordAttempts-l.fails, 0), m.saveLock(key, l)
}

func (m *Manager) clearLock(key string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.locks[key] = &lockout{}
	return m.saveLock(key, m.locks[key])
}

// live süresi dolmamış oturumu döner; dolmuşsa kapatır. m.mu tutulurken çağrılır.
func (m *Manager) live(id string) *session {
	s := m.sessions[id]
	if s == nil {
		return nil
	}
	if m.o.Now().Sub(s.last) >= s.idle {
		m.end(s, ReasonIdle)
		return nil
	}
	return s
}

func (m *Manager) status(s *session) Status {
	return Status{Active: true, Idle: s.idle, Remaining: s.idle - m.o.Now().Sub(s.last)}
}

func (m *Manager) arm(s *session) {
	if s.timer != nil {
		s.timer.Stop()
	}
	s.timer = time.AfterFunc(max(s.idle-m.o.Now().Sub(s.last), time.Millisecond), func() {
		m.mu.Lock()
		defer m.mu.Unlock()
		if m.sessions[s.subject.ID] == s && m.live(s.subject.ID) != nil {
			m.arm(s) // arada dokunuldu
		}
	})
}

// end oturumu kapatır ve bildirir. m.mu tutulurken çağrılır.
func (m *Manager) end(s *session, reason string) {
	delete(m.sessions, s.subject.ID)
	if s.timer != nil {
		s.timer.Stop()
	}
	m.notify(s.subject.ID, Status{}, reason)
	m.enqueue(func() {
		m.o.Log.Info("Yönetici Modu kapandı", "client", s.subject.Name, "reason", reason)
		if err := m.write(context.Background(), s.subject, "elevation.end", audit.ResultAllowed, reason); err != nil {
			m.o.Log.Error("denetim günlüğü yazılamadı", "err", err)
		}
	})
}

func (m *Manager) notify(id string, st Status, reason string) {
	if f := m.o.Changed; f != nil {
		m.enqueue(func() { f(id, st, reason) })
	}
}

// enqueue işi kilit dışında, geliş sırasıyla çalıştırır. m.mu tutulurken çağrılır.
func (m *Manager) enqueue(f func()) {
	if m.events == nil {
		m.events = make(chan func(), 256)
		go func(ch <-chan func()) {
			for f := range ch {
				f()
			}
		}(m.events)
	}
	select {
	case m.events <- f:
	default:
		go f() // kuyruk dolu: çağıran beklemesin
	}
}

// Touch gerçek bir dokunuşu sayar; süre baştan başlar.
func (m *Manager) Touch(id string) Status {
	m.mu.Lock()
	defer m.mu.Unlock()
	s := m.live(id)
	if s == nil {
		return Status{}
	}
	s.last = m.o.Now()
	return m.status(s)
}

// Status öznenin durumunu döner; süreyi uzatmaz.
func (m *Manager) Status(id string) Status {
	m.mu.Lock()
	defer m.mu.Unlock()
	if s := m.live(id); s != nil {
		return m.status(s)
	}
	return Status{}
}

// Active, Yönetici Modu açık mı.
func (m *Manager) Active(id string) bool { return m.Status(id).Active }

// End kullanıcının isteğiyle kapatır.
func (m *Manager) End(id string) { m.endID(id, ReasonEnded) }

// Revoke eşleşmesi kaldırılan kumandanın yetkisini kapatır.
func (m *Manager) Revoke(id string) { m.endID(id, ReasonRevoked) }

// EndUnproven, sınır konunca yönetici hesabıyla açılmamış öteki oturumları kapatır; sınırı koyan
// kumandanınki (keep) sürer.
func (m *Manager) EndUnproven(keep string) {
	if !m.AccountRequired() {
		return
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, s := range m.sessions {
		if id != keep && !s.admin {
			m.end(s, ReasonLimited)
		}
	}
}

// EndLocked, ayarlar kilitlenince ya da izin bitince ebeveyn parolasıyla açılmamış oturumları kapatır.
func (m *Manager) EndLocked() {
	m.mu.Lock()
	var open []*session
	for _, s := range m.sessions {
		if s.grant.Grade != GradeParent {
			open = append(open, s)
		}
	}
	m.mu.Unlock()
	for _, s := range open {
		if _, locked := m.LockedBy(s.subject.ID); !locked || s.via == "permit" && m.Permitted(s.subject.ID) {
			continue
		}
		m.mu.Lock()
		if m.sessions[s.subject.ID] == s {
			m.end(s, ReasonLocked)
		}
		m.mu.Unlock()
	}
}

// EndLocal bilgisayarın başında açılmış oturumları kapatır: bilgisayar çocuğa veriliyor (ADR-0071).
func (m *Manager) EndLocal() {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, s := range m.sessions {
		if s.subject.Local {
			m.end(s, ReasonEnded)
		}
	}
}

func (m *Manager) endID(id, reason string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if s := m.sessions[id]; s != nil {
		m.end(s, reason)
	}
}

// Connected öznenin yeni bağlantısını sayar.
func (m *Manager) Connected(id string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.conns[id]++
	if t := m.grace[id]; t != nil {
		t.Stop()
		delete(m.grace, id)
	}
}

// Disconnected bağlantı kapanınca çağrılır; son bağlantıysa bekleme süresi başlar.
func (m *Manager) Disconnected(id string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.conns[id]--; m.conns[id] > 0 {
		return
	}
	delete(m.conns, id)
	s := m.sessions[id]
	if s == nil {
		return
	}
	if s.subject.Local {
		m.end(s, ReasonDisconnected)
		return
	}
	var t *time.Timer
	t = time.AfterFunc(m.o.Grace, func() {
		m.mu.Lock()
		defer m.mu.Unlock()
		if m.grace[id] != t { // bu arada döndü
			return
		}
		delete(m.grace, id)
		if s := m.sessions[id]; s != nil {
			m.end(s, ReasonDisconnected)
		}
	})
	m.grace[id] = t
}

// SessionChanged Windows oturumu değişince çağrılır: yetki, onu açan kullanıcı değişmişse biter.
func (m *Manager) SessionChanged() {
	user, _ := m.consoleUser()
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, s := range m.sessions {
		if s.user != "" && !strings.EqualFold(s.user, user) {
			m.end(s, ReasonUserChanged)
		}
	}
}

// Require action'ı yalnız Yönetici Modu açıkken ve günlüğe yazılabildiyse geçirir.
func (m *Manager) Require(ctx context.Context, s Subject, action string) error {
	return m.RequireDetail(ctx, s, action, "")
}

// RequireDetail izin verilen satıra detail de yazar (ör. değişen ayarların adları).
func (m *Manager) RequireDetail(ctx context.Context, s Subject, action, detail string) error {
	if !m.Active(s.ID) {
		if err := m.write(ctx, s, action, audit.ResultDenied, "admin_required"); err != nil {
			m.o.Log.Error("denetim günlüğü yazılamadı", "err", err)
		}
		return ErrAdminRequired
	}
	return m.write(ctx, s, action, audit.ResultAllowed, detail)
}

// Strict: uzaktan yapılan her işlem Yönetici Modu ister.
func (m *Manager) Strict() bool { return m.o.Strict != nil && m.o.Strict() }

// RequireQuiet, Require gibidir ama izin verilen isteği günlüğe yazmaz: yalnız az önce
// yazılmış bir okumanın devamı (sonraki sayfa) için. Reddedilen yine yazılır.
func (m *Manager) RequireQuiet(ctx context.Context, s Subject, action string) error {
	if m.Active(s.ID) {
		return nil
	}
	return m.Require(ctx, s, action)
}

// Audit, okunacak denetim günlüğüdür; açılamadıysa nil.
func (m *Manager) Audit() *audit.Log { return m.o.Audit }

// Note, yetki istemeyen ama günlükte görünmesi gereken işi yazar; yazılamaması işi durdurmaz.
func (m *Manager) Note(s Subject, action string) {
	if err := m.write(context.Background(), s, action, audit.ResultAllowed, ""); err != nil {
		m.o.Log.Error("denetim günlüğü yazılamadı", "err", err)
	}
}

// Record sonradan belli olan bir sonucu yazar (ör. görüşmenin kabulü ve bitişi); yazılamaması
// işi durdurmaz.
func (m *Manager) Record(s Subject, action, result, detail string) {
	if err := m.write(context.Background(), s, action, result, detail); err != nil {
		m.o.Log.Error("denetim günlüğü yazılamadı", "err", err)
	}
}

// Failed izin verilmiş ama başarısız olmuş işi yazar; code protokol hata kodudur.
func (m *Manager) Failed(s Subject, action, code string) {
	if err := m.write(context.Background(), s, action, audit.ResultFailed, code); err != nil {
		m.o.Log.Error("denetim günlüğü yazılamadı", "err", err)
	}
}

func (m *Manager) write(ctx context.Context, s Subject, action, result, detail string) error {
	// Bağlantının kapanması günlük satırını yarıda bırakmasın.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 10*time.Second)
	defer cancel()
	if err := m.o.Audit.Write(ctx, audit.Entry{ClientID: s.Key(), ClientName: s.Name, Action: action, Result: result, Detail: detail}); err != nil {
		return fmt.Errorf("%w: %v", ErrAuditUnavailable, err)
	}
	return nil
}

// resultOf hatanın parolasız özetidir.
func resultOf(err error) string {
	var bp *BadPasswordError
	var lo *LockedOutError
	switch {
	case errors.As(err, &bp):
		return "bad_password"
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
	case errors.Is(err, ErrAccountRequired):
		return "account_required"
	case errors.Is(err, ErrNotAdmin):
		return "not_admin"
	case errors.Is(err, ErrBlank):
		return "blank_password"
	case errors.Is(err, ErrSignature):
		return "bad_signature"
	}
	return "error"
}
