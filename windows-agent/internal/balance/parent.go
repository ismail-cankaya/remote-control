package balance

import (
	"context"
	"crypto/pbkdf2"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"errors"
	"slices"
	"time"
	"unicode/utf8"

	"remotecontrol/windows-agent/internal/authz"
)

// Ebeveyn parolası ve ortak hesap (ADR-0070). Süre dolunca kararan ekran parola sorar: ebeveyn
// parolası konmuşsa onu, ortak hesapta konmamışsa Windows yönetici hesabınınkini. Parolanın
// kendisi hiçbir yerde saklanmaz.

const (
	parentMin = 4
	parentMax = 128
	// kdfRounds, OWASP'ın PBKDF2-HMAC-SHA256 için önerdiği sayıdır.
	kdfRounds = 600_000

	// chooseTime: doğru paroladan sonra seçim yapmak için geçen süre.
	chooseTime = time.Minute
	// parentIdle: "Ben kullanıyorum" bu kadar dokunulmayınca biter.
	parentIdle = 30 * time.Minute
)

// Shade.Password: ekranda hangi parolanın sorulduğu.
const (
	PasswordParent  = "parent"  // ebeveyn parolası
	PasswordWindows = "windows" // Shade.Account hesabının Windows parolası
)

// Ekrandaki seçimler.
const (
	ChoiceHalfHour = "30"
	ChoiceHour     = "60"
	ChoiceFree     = "free"   // bugün serbest
	ChoiceParent   = "parent" // ben kullanıyorum
)

// Ekranın parolaya yanıtı.
const (
	PadChoose = "choose" // parola doğru, seçim bekleniyor
	PadDone   = "done"
	PadWrong  = "wrong" // Left: kalan deneme
	PadWait   = "wait"  // Seconds: kilidin kalanı
	PadBlank  = "blank" // Windows hesabının parolası yok
	PadError  = "error"
	PadKeep   = "keep" // ekranda ne varsa kalsın
)

var (
	// ErrSharedAction: ortak hesapta ekran yalnız uyarır ya da kararır; kilit Windows parolasıyla,
	// yani çocuğun açamayacağı bir yerde değil, açılırdı.
	ErrSharedAction = errors.New("balance: ortak hesapta yalnız uyarı ve karartma")
	// ErrResetRemote: sıfırlama yalnız eşleşmiş telefondan yapılabilir.
	ErrResetRemote = errors.New("balance: sıfırlama yalnız telefondan")

	// ErrNoPhone: eşleşmiş telefon yokken sıfırlama telefona bırakılamaz.
	ErrNoPhone = errors.New("balance: eşleşmiş telefon yok")

	errWrong = errors.New("balance: parola yanlış")
)

// ShadeInput, kararan ekranda yapılandır; ikisi de boşsa bir şey yapılmadı.
type ShadeInput struct {
	Password string `json:"password"`
	Choice   string `json:"choice"`
}

// ShadeReply, ekranda gösterilecek durumdur; State boşsa parola bekleniyor.
type ShadeReply struct {
	State   string `json:"state"`
	Left    int    `json:"left"`
	Seconds int    `json:"seconds"`
}

// parentSecret, ebeveyn parolasının özeti ve ekranı açan Windows hesabıdır.
type parentSecret struct {
	opener     string // yönetici hesabın SID'i; ebeveyn parolası yokken ekranı o açar
	salt, hash []byte
	rounds     int
	// resetRemote: Windows parolasıyla sıfırlama yalnız eşleşmiş telefondan.
	resetRemote bool
}

func (p parentSecret) set() bool { return len(p.hash) > 0 }

func (p parentSecret) check(password string) error {
	if !p.set() || password == "" || len(password) > 4*parentMax {
		return errWrong
	}
	h, err := pbkdf2.Key(sha256.New, password, p.salt, p.rounds, len(p.hash))
	if err != nil {
		return err
	}
	if subtle.ConstantTimeCompare(h, p.hash) != 1 {
		return errWrong
	}
	return nil
}

func (p *parentSecret) put(password string, rounds int) error {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		return err
	}
	h, err := pbkdf2.Key(sha256.New, password, salt, rounds, 32)
	if err != nil {
		return err
	}
	p.salt, p.hash, p.rounds = salt, h, rounds
	return nil
}

// ParentState, ayarlarda görünendir.
type ParentState struct {
	Set         bool
	Account     string // ebeveyn parolası yokken ekranı açan Windows hesabı
	ResetRemote bool
}

// Parent ebeveyn parolasının durumudur.
func (e *Engine) Parent() ParentState {
	list, _ := e.o.Accounts()
	e.mu.Lock()
	defer e.mu.Unlock()
	return ParentState{Set: e.parent.set(), Account: e.nameOf(e.parent.opener, list), ResetRemote: e.remoteReset()}
}

// remoteReset: sıfırlama yalnız telefondan. Eşleşmiş telefon kalmadıysa geçersizdir; yoksa parolasını
// unutan ebeveyn dışarıda kalırdı. e.mu altında çağrılır.
func (e *Engine) remoteReset() bool {
	return e.parent.resetRemote && (e.o.Paired == nil || e.o.Paired())
}

// ParentSet: ebeveyn parolası konmuş.
func (e *Engine) ParentSet() bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.parent.set()
}

// CheckParent ebeveyn parolasını doğrular; denemeleri saymak çağırana kalır.
func (e *Engine) CheckParent(password string) error {
	e.mu.Lock()
	p := e.parent
	e.mu.Unlock()
	return p.check(password)
}

// nameOf hesabın bugünkü adıdır; bilgisayarda yoksa son bilinen. e.mu altında çağrılır.
func (e *Engine) nameOf(sid string, list []Account) string {
	if sid == "" {
		return ""
	}
	if i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid }); i >= 0 {
		return list[i].Name
	}
	if a := e.accounts[sid]; a != nil {
		return a.name
	}
	return ""
}

// CanAdmin: hesap Windows parolasıyla yetki verebilir: sınırı yok ya da ortak hesap.
func (e *Engine) CanAdmin(sid string) bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.canAdmin(sid)
}

func (e *Engine) canAdmin(sid string) bool {
	a := e.accounts[sid]
	return a == nil || !a.limited() && a.profile == "" || a.shared
}

// Shared: hesap ortak kullanılıyor.
func (e *Engine) Shared(sid string) bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	a := e.accounts[sid]
	return a != nil && a.shared
}

func (e *Engine) try(key string, verify func() error) error {
	if e.o.Try == nil {
		return authz.ErrAuditUnavailable
	}
	return e.o.Try(key, verify)
}

// windows bir Windows yönetici hesabını doğrular ve SID'ini döner. Sınırlı ve ortak olmayan hesap
// uygun değildir.
func (e *Engine) windows(key, account, password string) (sid string, err error) {
	if account == "" {
		return "", authz.ErrPasswordRequired
	}
	if e.o.Windows == nil {
		return "", authz.ErrAuditUnavailable
	}
	err = e.try(key, func() error {
		var err error
		if sid, err = e.o.Windows(account, password); err != nil {
			return err
		}
		if !e.CanAdmin(sid) {
			return authz.ErrNotAdmin
		}
		return nil
	})
	return sid, err
}

// Share hesabın ortak kullanıldığını işaretler: sınır, kendi yöneticisine de konabilir ve süre
// dolunca ekran parolayla açılır. Açarken ekranı açacak parola bir kez sorulur (ebeveyn parolası,
// yoksa account hesabının Windows parolası); doğrulanmadan hiçbir şey değişmez.
func (e *Engine) Share(key, sid string, on bool, account, password string) error {
	opener := ""
	if on && e.Shared(sid) {
		return nil
	}
	if on {
		var err error
		if e.ParentSet() {
			if password == "" {
				return authz.ErrPasswordRequired
			}
			err = e.try(key, func() error { return e.CheckParent(password) })
		} else {
			opener, err = e.windows(key, account, password)
		}
		if err != nil {
			return err
		}
	}
	list, err := e.o.Accounts()
	if err != nil {
		return err
	}
	e.mu.Lock()
	err = e.share(sid, on, opener, list)
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (e *Engine) share(sid string, on bool, opener string, list []Account) error {
	a := e.accounts[sid]
	if a == nil {
		i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid })
		if i < 0 {
			return ErrUnknown
		}
		a = newAccount(sid, list[i].Name)
		e.roll(a, e.o.Now().Round(0))
	}
	if a.kid {
		return ErrUnknown
	}
	if !on && (a.limited() || a.profile != "") && !e.otherAdmin(sid, list) {
		return ErrNoOtherAdmin
	}
	if on {
		for i := range a.rules { // ortak hesapta kilit ve uyku yok
			if r := a.rules[i]; r.Action != ActionWarn && r.Action != ActionDim {
				r.Action = ActionDim
				if _, err := e.s.saveRule(a, r); err != nil {
					return err
				}
				a.rules[i] = r
			}
		}
	}
	p := e.parent
	if opener != "" {
		p.opener = opener
	}
	if err := e.s.share(a, on, p); err != nil {
		return err
	}
	a.shared, e.parent = on, p
	if !on {
		if a.child != ChildAlways { // yalnız seçilince bağlıydı
			a.profile = ""
		}
		a.child = ChildAlways
	}
	e.accounts[sid] = a
	return nil
}

// otherAdmin: sid sınırlanırsa Windows parolasıyla yetki verebilecek başka yönetici kalıyor.
func (e *Engine) otherAdmin(sid string, list []Account) bool {
	return slices.ContainsFunc(list, func(x Account) bool { return x.Admin && x.SID != sid && e.canAdmin(x.SID) })
}

// ParentChange ebeveyn parolasındaki değişikliktir.
type ParentChange struct {
	// New nil ise parola değişmez, boş ise kaldırılır.
	New *string
	// Current bugünkü ebeveyn parolasıdır. Boşsa Account ve Password ile bir Windows yöneticisi
	// istenir: ilk kez koyarken ya da unutulunca.
	Current, Account, Password string
	ResetRemote                *bool
	// Remote: istek eşleşmiş bir telefondan. Admin: Yönetici Modu açık.
	Remote, Admin bool
}

// SetParent ebeveyn parolasını koyar, değiştirir ya da kaldırır. reset: bugünkü parola
// bilinmeden, Windows yöneticisiyle değişti.
func (e *Engine) SetParent(key string, c ParentChange) (reset bool, err error) {
	if c.New != nil && *c.New != "" {
		if n := utf8.RuneCountInString(*c.New); n < parentMin || n > parentMax || !utf8.ValidString(*c.New) {
			return false, ErrInvalid
		}
	}
	e.mu.Lock()
	set, remoteOnly := e.parent.set(), e.remoteReset()
	e.mu.Unlock()
	if !set && (c.New == nil || *c.New == "") || c.New == nil && c.ResetRemote == nil {
		return false, ErrInvalid
	}
	if c.ResetRemote != nil && *c.ResetRemote && e.o.Paired != nil && !e.o.Paired() {
		return false, ErrNoPhone
	}
	opener := ""
	switch {
	case set && c.Current != "":
		err = e.try(key, func() error { return e.CheckParent(c.Current) })
	case set && remoteOnly && !c.Remote:
		return false, ErrResetRemote
	case set && c.Account == "":
		return false, authz.ErrPasswordRequired
	default:
		reset = set
		opener, err = e.windows(key, c.Account, c.Password)
		if !set && c.Admin && errors.Is(err, authz.ErrBlank) { // Windows parolası olmayan bilgisayar
			opener, err = "", nil
		}
	}
	if err != nil {
		return false, err
	}
	list, err := e.o.Accounts()
	if err != nil {
		return false, err
	}
	var fresh parentSecret
	switch {
	case c.New == nil:
	case *c.New != "":
		if err := fresh.put(*c.New, e.rounds); err != nil {
			return false, err
		}
	default:
		if opener, err = e.openerFor(opener, list); err != nil {
			return false, err
		}
	}
	e.mu.Lock()
	err = func() error {
		p := e.parent
		if opener != "" {
			p.opener = opener
		}
		if c.New != nil {
			p.salt, p.hash, p.rounds = fresh.salt, fresh.hash, fresh.rounds
		}
		if c.ResetRemote != nil {
			p.resetRemote = *c.ResetRemote
		}
		if !p.set() {
			p.resetRemote = false
		}
		if err := e.s.saveParent(p); err != nil {
			return err
		}
		e.parent = p
		for _, l := range e.live { // eski parolayla açılmış seçim ekranı kapansın
			l.openUntil = 0
		}
		return nil
	}()
	e.mu.Unlock()
	if err != nil {
		return false, err
	}
	e.changed()
	return reset, nil
}

// openerFor, ebeveyn parolası kalkınca ortak hesabın ekranını açacak Windows yöneticisini seçer.
// Parolası olan yönetici yoksa ErrBlank: ekranı kimse açamazdı.
func (e *Engine) openerFor(first string, list []Account) (string, error) {
	e.mu.Lock()
	need := false
	for _, a := range e.accounts {
		need = need || a.shared
	}
	try := []string{first, e.parent.opener}
	for _, x := range list {
		if x.Admin && e.canAdmin(x.SID) {
			try = append(try, x.SID)
		}
	}
	e.mu.Unlock()
	if !need {
		return first, nil
	}
	for _, sid := range try {
		i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid && x.Admin })
		if i < 0 || e.o.Windows == nil {
			continue
		}
		if _, err := e.o.Windows(list[i].Name, ""); !errors.Is(err, authz.ErrBlank) {
			return sid, nil
		}
	}
	return "", authz.ErrBlank
}

// padFor, kararan ekranda sorulacak paroladır. e.mu altında çağrılır.
func (e *Engine) padFor(a *account, v *Shade) {
	switch {
	case e.parent.set():
		v.Password = PasswordParent
	case a.shared:
		v.Password = PasswordWindows
	}
}

// openerName ekranda yazan Windows hesabıdır; karartma sürdükçe bir kez okunur.
func (e *Engine) openerName(session uint32) string {
	e.mu.Lock()
	l := e.live[session]
	name := ""
	if l != nil {
		name = l.opener
	}
	e.mu.Unlock()
	if name != "" || l == nil {
		return name
	}
	name = e.Parent().Account
	e.mu.Lock()
	l.opener = name
	e.mu.Unlock()
	return name
}

// pad kararan ekranın parola kutusunu yürütür; karartma kalkınca ya da süreç kapanınca biter.
// Her oturumda bir tane çalışır.
func (e *Engine) pad(ctx context.Context, session uint32) {
	e.mu.Lock()
	l := e.live[session]
	if l == nil || l.pad || e.o.ShadeWait == nil {
		e.mu.Unlock()
		return
	}
	l.pad = true
	e.mu.Unlock()
	go func() {
		defer func() {
			e.mu.Lock()
			l.pad = false
			e.mu.Unlock()
		}()
		var reply ShadeReply
		for ctx.Err() == nil {
			in, err := e.o.ShadeWait(ctx, session, reply)
			if err != nil {
				return // sonraki adımda yeniden
			}
			e.mu.Lock()
			up := l.dimmed && e.live[session] == l
			e.mu.Unlock()
			if !up {
				return
			}
			if reply = e.padInput(session, in); reply.State == PadDone {
				return
			}
		}
	}()
}

// padInput ekranda yazılanı ya da seçileni işler.
func (e *Engine) padInput(session uint32, in ShadeInput) ShadeReply {
	switch {
	case in.Choice != "":
		ok, err := e.choose(session, in.Choice)
		if err != nil {
			e.o.Log.Error("ekrandaki seçim kaydedilemedi", "err", err)
			return ShadeReply{State: PadError}
		}
		if ok {
			return ShadeReply{State: PadDone}
		}
		return ShadeReply{}
	case in.Password != "":
		return e.unlock(session, in.Password)
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	if l := e.live[session]; l != nil && l.openUntil != 0 && l.openUntil <= e.o.Awake() {
		l.openUntil = 0 // seçim yapılmadı: yeniden parola
		return ShadeReply{}
	}
	return ShadeReply{State: PadKeep}
}

func (e *Engine) unlock(session uint32, password string) ShadeReply {
	list, err := e.o.Accounts()
	if err != nil {
		e.o.Log.Warn("Windows hesapları okunamadı", "err", err)
		return ShadeReply{State: PadError}
	}
	e.mu.Lock()
	l := e.live[session]
	if l == nil || !l.dimmed {
		e.mu.Unlock()
		return ShadeReply{}
	}
	sid, name := l.sid, e.nameOf(l.sid, list)
	if a := e.who(sid); a != nil && a.kid {
		name = a.name
	}
	set, account := e.parent.set(), e.nameOf(e.parent.opener, list)
	e.mu.Unlock()
	err = e.try("screen:"+sid, func() error {
		if set {
			return e.CheckParent(password)
		}
		if account == "" || e.o.Windows == nil {
			return authz.ErrNotAdmin
		}
		_, err := e.o.Windows(account, password)
		return err
	})
	var bad *authz.BadPasswordError
	var locked *authz.LockedOutError
	switch {
	case err == nil:
		e.mu.Lock()
		l.openUntil = e.o.Awake() + chooseTime
		e.mu.Unlock()
		return ShadeReply{State: PadChoose}
	case errors.As(err, &bad):
		e.event(Event{Kind: EventBadPassword, Account: name})
		if bad.Remaining == 0 {
			return ShadeReply{State: PadWait, Seconds: int(authz.LockoutDuration / time.Second)}
		}
		return ShadeReply{State: PadWrong, Left: bad.Remaining}
	case errors.As(err, &locked):
		return ShadeReply{State: PadWait, Seconds: int((locked.RetryAfter + time.Second - 1) / time.Second)}
	case errors.Is(err, authz.ErrBlank):
		return ShadeReply{State: PadBlank}
	}
	e.o.Log.Warn("ekran parolayla açılamadı", "err", err)
	return ShadeReply{State: PadError}
}

// choose doğru paroladan sonraki seçimi, o an süresi dolmuş kurallara uygular. ok=false: parolanın
// süresi geçmiş.
func (e *Engine) choose(session uint32, choice string) (ok bool, err error) {
	var d time.Duration
	switch choice {
	case ChoiceHalfHour:
		d = 30 * time.Minute
	case ChoiceHour:
		d = time.Hour
	case ChoiceFree, ChoiceParent:
	default:
		return false, ErrInvalid
	}
	x := Event{Kind: EventUnlock, Action: choice}
	e.mu.Lock()
	err = func() error {
		l := e.live[session]
		if l == nil || l.locked || l.openUntil <= e.o.Awake() {
			return nil
		}
		w, a := e.accounts[l.sid], e.who(l.sid)
		if a == nil {
			return nil
		}
		x.Account = a.name
		if err := e.setPaused(a, false); err != nil {
			return err
		}
		wall := e.o.Now().Round(0)
		if choice == ChoiceParent {
			if w.child != ChildAlways { // çocuk yeniden açılana dek sayılmaz
				if err := e.s.saveChild(w.sid, ChildOff); err != nil {
					return err
				}
				e.childChanged(w, ChildOff)
			} else {
				l.parent, l.parentSeen = true, e.o.Awake()
			}
		} else {
			e.roll(a, wall)
			var whole bool
			for _, id := range l.due {
				if r := a.rule(id); r != nil {
					whole = whole || r.whole()
					x.App = r.App.Name
				}
			}
			for i := range a.rules {
				r := &a.rules[i]
				if !slices.Contains(l.due, r.ID) && !(whole && r.whole()) {
					continue
				}
				if err := e.give(a, r, wall, d); err != nil {
					return err
				}
				delete(l.rules, r.ID)
			}
			if l.blocked != nil {
				e.letIn(a, l.blocked, d)
				x.App = l.blocked.Name
			}
			if whole {
				x.App = ""
			}
			if l.onBreak {
				e.skipBreak(a, d)
				l.onBreak = false
			}
			if len(l.due) > 0 {
				e.logExtra(a, x.App, d)
			}
		}
		ok, l.openUntil = true, 0
		return nil
	}()
	e.mu.Unlock()
	if ok && err == nil {
		e.event(x)
		e.changed()
	}
	return ok && err == nil, err
}

// give kuralın en az d kadar daha açık kalmasını sağlar; d 0 ise kuralı bugünlük durdurur.
// Bekleyen ek süre isteği düşer. e.mu altında çağrılır.
func (e *Engine) give(a *account, r *Rule, wall time.Time, d time.Duration) error {
	next := *r
	if v := e.judge(a, *r, wall); d == 0 {
		next.SkipDay = a.day
	} else if v.Skipped || v.Off || v.Endless || v.FreeDay || !v.Over && v.Remaining >= d {
		return nil
	} else {
		if !v.Over {
			d -= v.Remaining
		}
		e.grant(a, &next, wall, d)
	}
	if _, err := e.s.saveRule(a, next); err != nil {
		return err
	}
	*r = next
	e.settle(a, r.ID)
	return nil
}

func (s store) loadParent() (p parentSecret, err error) {
	err = s.db.QueryRow(`SELECT opener, salt, hash, rounds, reset_remote FROM balance_parent WHERE id = 1`).
		Scan(&p.opener, &p.salt, &p.hash, &p.rounds, &p.resetRemote)
	if errors.Is(err, sql.ErrNoRows) {
		err = nil
	}
	return p, err
}

const upsertParent = `INSERT INTO balance_parent (id, opener, salt, hash, rounds, reset_remote) VALUES (1, ?, ?, ?, ?, ?)
	ON CONFLICT (id) DO UPDATE SET opener = excluded.opener, salt = excluded.salt, hash = excluded.hash, rounds = excluded.rounds, reset_remote = excluded.reset_remote`

func (s store) saveParent(p parentSecret) error {
	_, err := s.db.Exec(upsertParent, p.opener, p.salt, p.hash, p.rounds, p.resetRemote)
	return err
}

// share hesabı ve ekranı açacak Windows hesabını birlikte yazar.
func (s store) share(a *account, on bool, p parentSecret) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(upsertAccount, a.sid, a.name, a.zone, a.day); err != nil {
		return err
	}
	if _, err := tx.Exec(`UPDATE balance_accounts SET shared = ?1, profile = CASE WHEN ?1 OR child = 0 THEN profile ELSE '' END, child = CASE WHEN ?1 THEN child ELSE 0 END WHERE sid = ?2`, on, a.sid); err != nil {
		return err
	}
	if _, err := tx.Exec(upsertParent, p.opener, p.salt, p.hash, p.rounds, p.resetRemote); err != nil {
		return err
	}
	return tx.Commit()
}

func (s store) dropAsk(id int64) error {
	_, err := s.db.Exec(`DELETE FROM balance_asks WHERE id = ?`, id)
	return err
}
