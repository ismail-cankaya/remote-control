package balance

import (
	"context"
	"fmt"
	"io"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

const (
	tickEvery  = 5 * time.Second
	flushEvery = 20 * time.Second
	// maxStep'ten uzun ara sayılmaz: bilgisayar uyudu ya da hizmet durdu.
	maxStep = 30 * time.Second
	// idleAfter süresince dokunulmaz ve ses çalmazsa sayaç durur.
	idleAfter = 5 * time.Minute
	// soundHold, sessiz sahnelerin sayacı durdurmaması içindir.
	soundHold = time.Minute
	// clockSlack'ten büyük saat değişikliği bildirilir.
	clockSlack = 2 * time.Minute
	callTime   = 3 * time.Second

	dayFormat = "2006-01-02"
)

// Session, ekranı kullanan bir Windows oturumudur.
type Session struct {
	ID     uint32
	SID    string
	Name   string // `ALAN\kullanıcı`
	Locked bool
}

// Activity, yardımcının bildirdiğidir.
type Activity struct {
	Idle  time.Duration // son tuş ya da fare hareketinden beri
	Sound bool
}

// Account, bilgisayardaki açık bir Windows hesabıdır.
type Account struct {
	SID, Name string
	Admin     bool
}

// Uyarı türleri.
const (
	NoticeSoon = "soon" // süre azaldı
	NoticeOver = "over" // süre doldu
)

// Notice, oturumdaki kişiye gösterilen uyarıdır.
type Notice struct {
	Kind   string
	Left   time.Duration // NoticeSoon: kalan süre
	Action string
	// In: eyleme kalan süre; eylem uyarıysa 0.
	In time.Duration
}

// Olaylar (günlük ve yönetici bildirimi).
const (
	EventClock   = "clock"   // bilgisayarın saati beklenmedik değişti
	EventReached = "reached" // bir hesabın süresi doldu
)

// Event, günlüğe yazılacak bir olaydır.
type Event struct {
	Kind    string
	Account string
	Action  string
	Jump    time.Duration // EventClock: ileri +, geri -
}

// Options bağımlılıklardır.
type Options struct {
	DB  *db.DB
	Log *slog.Logger

	Sessions func() ([]Session, error)
	// Activity: ok=false → bilinmiyor, oturum etkin sayılır.
	Activity func(ctx context.Context, session uint32) (a Activity, ok bool)
	Notify   func(ctx context.Context, session uint32, n Notice) error
	Lock     func(ctx context.Context, session uint32) error
	// Disconnect oturumu yardımcısız olarak ekrandan ayırır; programlar açık kalır.
	Disconnect func(session uint32) error
	Accounts   func() ([]Account, error)

	Zone func() string // bilgisayarın saat dilimi
	// Offset, dilimin t anındaki UTC farkıdır (saniye).
	Offset func(zone string, t time.Time) (seconds int, ok bool)
	Now    func() time.Time
	Uptime func() time.Duration // açılıştan beri, uyku dahil
	Awake  func() time.Duration // açılıştan beri, uyku hariç

	// LockWait: kilit bu sürede görünmezse oturum ekrandan ayrılır; 0 → 4 sn.
	LockWait time.Duration

	Event   func(Event) // nil olabilir
	Changed func()      // durum değişti; nil olabilir
}

// live, ekrandaki bir oturumun kilitsiz geçen dönemidir.
type live struct {
	sid       string
	locked    bool
	lastSound time.Duration // Awake; 0: yok
	rules     map[int64]*stretch
}

type stretch struct {
	noticeAt time.Duration // 0: bu dönemde uyarılmadı
	over     bool          // dolduğu söylendi
}

// Engine süreyi sayar ve kuralları uygular.
type Engine struct {
	o Options
	s store

	mu       sync.Mutex
	accounts map[string]*account
	live     map[uint32]*live

	// yalnız tick
	started                      bool
	lastWall                     time.Time
	lastUp, lastAwake, lastFlush time.Duration
	sessions                     []Session
}

// Open tabloları kurar ve kayıtları okur.
func Open(o Options) (*Engine, error) {
	if o.Log == nil {
		o.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	if o.Now == nil {
		o.Now = time.Now
	}
	if o.LockWait == 0 {
		o.LockWait = 4 * time.Second
	}
	s, err := openStore(o.DB)
	if err != nil {
		return nil, err
	}
	acc, err := s.load()
	if err != nil {
		return nil, err
	}
	return &Engine{o: o, s: s, accounts: acc, live: map[uint32]*live{}}, nil
}

// SetHooks bildirimleri sonradan bağlar; Run'dan önce çağrılmalıdır.
func (e *Engine) SetHooks(event func(Event), changed func()) { e.o.Event, e.o.Changed = event, changed }

// Run ctx bitene dek sayar; biterken kalanı yazar.
func (e *Engine) Run(ctx context.Context) {
	t := time.NewTicker(tickEvery)
	defer t.Stop()
	for {
		e.tick(ctx)
		select {
		case <-ctx.Done():
			e.mu.Lock()
			e.flushAll()
			e.mu.Unlock()
			return
		case <-t.C:
		}
	}
}

func (e *Engine) changed() {
	if e.o.Changed != nil {
		e.o.Changed()
	}
}

func (e *Engine) event(x Event) {
	if e.o.Event != nil {
		e.o.Event(x)
	}
}

func (e *Engine) tick(ctx context.Context) {
	wall, up, awake := e.o.Now().Round(0), e.o.Uptime(), e.o.Awake()
	var step time.Duration
	woke := false
	if e.started {
		step = awake - e.lastAwake
		if step > maxStep || (up-e.lastUp)-step > maxStep {
			woke = true
		}
		if step > maxStep {
			step = 0
		}
		if jump := wall.Sub(e.lastWall) - (up - e.lastUp); jump.Abs() > clockSlack {
			e.o.Log.Warn("bilgisayarın saati beklenmedik değişti", "jump", jump)
			if e.AnyLimits() {
				e.event(Event{Kind: EventClock, Jump: jump.Round(time.Second)})
			}
		}
	}
	e.started, e.lastWall, e.lastUp, e.lastAwake = true, wall, up, awake

	if list, err := e.o.Sessions(); err != nil {
		e.o.Log.Warn("Windows oturumları okunamadı; öncekiler sayılıyor", "err", err)
	} else {
		e.sessions = list
	}
	activity := map[uint32]Activity{}
	for _, s := range e.sessions {
		if s.Locked {
			continue
		}
		c, cancel := context.WithTimeout(ctx, callTime)
		if a, ok := e.o.Activity(c, s.ID); ok {
			activity[s.ID] = a
		} else {
			activity[s.ID] = Activity{Sound: true} // bilinmiyor: etkin
		}
		cancel()
	}

	e.mu.Lock()
	effects, changed := e.count(wall, awake, step, woke, activity)
	if awake-e.lastFlush >= flushEvery {
		e.lastFlush = awake
		e.flushAll()
	}
	e.mu.Unlock()
	for _, f := range effects {
		f(ctx)
	}
	if changed {
		e.changed()
	}
}

// count bir adımı sayar ve yapılacakları döner. e.mu altında çağrılır.
func (e *Engine) count(wall time.Time, awake, step time.Duration, woke bool, activity map[uint32]Activity) (effects []func(context.Context), changed bool) {
	counted, present := map[string]bool{}, map[uint32]bool{}
	for _, s := range e.sessions {
		present[s.ID] = true
		a := e.accounts[s.SID]
		if a == nil {
			a = newAccount(s.SID, s.Name)
			e.accounts[s.SID] = a
		}
		if s.Name != "" {
			a.name = s.Name
		}
		if ahead := a.ahead; e.roll(a, wall) || ahead != a.ahead {
			changed = true
		}
		l, first := e.live[s.ID], false
		if l == nil || l.sid != s.SID {
			l, first = &live{sid: s.SID, rules: map[int64]*stretch{}}, true
			e.live[s.ID] = l
		}
		if s.Locked {
			l.locked = true
			continue
		}
		if l.locked || woke {
			l.rules = map[int64]*stretch{}
		}
		l.locked = false
		act := activity[s.ID]
		if act.Sound {
			l.lastSound = awake
		}
		active := act.Idle < idleAfter || l.lastSound > 0 && awake-l.lastSound < soundHold
		if active && !first && !counted[s.SID] {
			counted[s.SID] = true
			a.used += step
			a.pending += step
		}
		for _, r := range a.rules {
			fx, ch := e.apply(s, a, r, l, awake)
			effects = append(effects, fx...)
			changed = changed || ch
		}
	}
	for id := range e.live {
		if !present[id] {
			delete(e.live, id)
		}
	}
	return effects, changed
}

// apply kuralın uyarı ve eylemini seçer. e.mu altında çağrılır.
func (e *Engine) apply(s Session, a *account, r Rule, l *live, awake time.Duration) (effects []func(context.Context), changed bool) {
	v := Evaluate(r, a.day, a.used)
	st := l.rules[r.ID]
	if st == nil {
		st = &stretch{}
		l.rules[r.ID] = st
	}
	notify := func(n Notice) {
		n.Action = r.Action
		effects = append(effects, func(ctx context.Context) {
			c, cancel := context.WithTimeout(ctx, callTime)
			defer cancel()
			if err := e.o.Notify(c, s.ID, n); err != nil {
				e.o.Log.Warn("süre uyarısı gösterilemedi", "err", err)
			}
		})
	}
	switch {
	case v.Skipped || v.Remaining > earlyWarning:
		*st = stretch{}
		return effects, false
	case v.Remaining > Grace:
		*st = stretch{}
		if a.warned[r.ID] != a.day {
			a.warned[r.ID] = a.day
			notify(Notice{Kind: NoticeSoon, Left: v.Remaining})
		}
		return effects, false
	case !v.Over:
		if st.noticeAt == 0 {
			st.noticeAt = awake
			a.warned[r.ID] = a.day
			notify(Notice{Kind: NoticeSoon, Left: v.Remaining})
		}
		return effects, false
	}
	if a.told[r.ID] != a.day {
		a.told[r.ID] = a.day
		changed = true
		x := Event{Kind: EventReached, Account: a.name, Action: r.Action}
		effects = append(effects, func(context.Context) { e.event(x) })
	}
	if st.noticeAt == 0 {
		st.noticeAt = awake
	}
	due := st.noticeAt + Grace - awake
	if !st.over {
		st.over = true
		n := Notice{Kind: NoticeOver}
		if r.Action == ActionLock {
			n.In = max(due, 0)
		}
		if r.Action != ActionLock || due > 0 {
			notify(n)
		}
	}
	if r.Action != ActionLock || due > 0 {
		return effects, changed
	}
	return append(effects, func(ctx context.Context) { e.lock(ctx, s.ID) }), changed
}

// lock oturumu kilitler; kilit gelmezse (yardımcı kapalı, ilke) oturumu ekrandan ayırır.
func (e *Engine) lock(ctx context.Context, session uint32) {
	c, cancel := context.WithTimeout(ctx, callTime)
	err := e.o.Lock(c, session)
	cancel()
	if err == nil && e.lockSeen(ctx, session) {
		return
	}
	e.o.Log.Warn("süre doldu ama ekran kilitlenmedi; oturum ayrılıyor", "err", err)
	if err := e.o.Disconnect(session); err != nil {
		e.o.Log.Error("süre doldu ama oturum ayrılamadı", "err", err)
	}
}

// lockSeen kilidin geldiğini görene kadar bekler. Görülen kilit hemen işlenir: iki sayım
// arasında açılırsa yine uyarı süresi verilir.
func (e *Engine) lockSeen(ctx context.Context, session uint32) bool {
	for end := time.Now().Add(e.o.LockWait); ; {
		list, err := e.o.Sessions()
		i := slices.IndexFunc(list, func(s Session) bool { return s.ID == session })
		if err == nil && (i < 0 || list[i].Locked) {
			e.mu.Lock()
			if l := e.live[session]; l != nil {
				l.locked = true
			}
			e.mu.Unlock()
			return true
		}
		if ctx.Err() != nil || !time.Now().Before(end) {
			return false
		}
		time.Sleep(200 * time.Millisecond)
	}
}

// today, hesabın diliminde t anının günüdür.
func (e *Engine) today(a *account, t time.Time) string {
	zone := a.zone
	if len(a.rules) == 0 || zone == "" {
		zone = e.o.Zone()
	}
	off, ok := e.o.Offset(zone, t)
	if !ok {
		off, _ = e.o.Offset(e.o.Zone(), t)
	}
	return t.UTC().Add(time.Duration(off) * time.Second).Format(dayFormat)
}

// roll günü ilerletir. Sınırı olan hesabın günü geri gitmez: saati geri almak yeni süre vermez.
func (e *Engine) roll(a *account, wall time.Time) (moved bool) {
	d := e.today(a, wall)
	switch {
	case d == a.day:
		a.ahead = false
		return false
	case d < a.day && len(a.rules) > 0:
		if !a.ahead {
			e.o.Log.Warn("saat geri alınmış; sayılan gün değişmedi", "day", a.day, "clock", d)
		}
		a.ahead = true
		return false
	}
	e.move(a, d)
	return true
}

// move hesabı d gününe geçirir.
func (e *Engine) move(a *account, d string) {
	if a.pending > 0 {
		e.flush(a)
	}
	used, err := e.s.usage(a.sid, d)
	if err != nil {
		e.o.Log.Error("kullanım okunamadı", "err", err)
	}
	a.day, a.used, a.pending, a.ahead = d, used, 0, false
	if err := e.s.saveAccount(a); err != nil {
		e.o.Log.Error("gün kaydedilemedi", "err", err)
	}
	if err := e.s.purge(a.sid); err != nil {
		e.o.Log.Warn("eski kullanım silinemedi", "err", err)
	}
}

func (e *Engine) flush(a *account) {
	if err := e.s.flush(a); err != nil {
		e.o.Log.Error("kullanım yazılamadı; bellekte sayılıyor", "err", err)
		return
	}
	a.pending = 0
}

func (e *Engine) flushAll() {
	for _, a := range e.accounts {
		if a.pending > 0 {
			e.flush(a)
		}
	}
}

// AnyLimits: bilgisayarda en az bir süre sınırı var.
func (e *Engine) AnyLimits() bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	for _, a := range e.accounts {
		if len(a.rules) > 0 {
			return true
		}
	}
	return false
}

// Limited: hesabın süre sınırı var.
func (e *Engine) Limited(sid string) bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	a := e.accounts[sid]
	return a != nil && len(a.rules) > 0
}

// RuleState, kural ve bugünkü sonucudur.
type RuleState struct {
	Rule
	Verdict
}

// AccountState, bir hesabın bugünkü durumudur.
type AccountState struct {
	Account
	Current bool // şu an ekranda
	Day     string
	Used    time.Duration
	Ahead   bool   // saat geri alınmış; gün ilerlemesini bekliyor
	Zone    string // sınırı varsa saklanan dilim
	Rules   []RuleState
}

// State bilgisayardaki açık hesapları ve bugün kullanılanları döner; ekrandaki başta.
func (e *Engine) State() ([]AccountState, error) {
	list, err := e.o.Accounts()
	if err != nil {
		return nil, err
	}
	now := e.o.Now().Round(0)
	e.mu.Lock()
	defer e.mu.Unlock()
	current := map[string]bool{}
	for _, l := range e.live {
		current[l.sid] = true
	}
	known := map[string]bool{}
	for _, x := range list {
		known[x.SID] = true
	}
	for sid, a := range e.accounts { // yerel olmayan hesap ya da sonradan kapatılan
		if !known[sid] && (current[sid] || len(a.rules) > 0) {
			list = append(list, Account{SID: sid, Name: a.name})
		}
	}
	out := make([]AccountState, 0, len(list))
	for _, x := range list {
		st := AccountState{Account: x, Current: current[x.SID]}
		a := e.accounts[x.SID]
		if a == nil {
			a = newAccount(x.SID, x.Name)
		} else {
			e.roll(a, now) // oturumu kapalı hesabın günü de ilerlesin
		}
		st.Day, st.Used, st.Ahead = a.day, a.used, a.ahead
		if st.Day == "" {
			st.Day = e.today(a, now)
		}
		if len(a.rules) > 0 {
			st.Zone = a.zone
		}
		for _, r := range a.rules {
			st.Rules = append(st.Rules, RuleState{r, Evaluate(r, a.day, a.used)})
		}
		out = append(out, st)
	}
	slices.SortStableFunc(out, func(x, y AccountState) int {
		if x.Current != y.Current {
			if x.Current {
				return -1
			}
			return 1
		}
		return strings.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name))
	})
	return out, nil
}

// Save hesabın günlük sınırını koyar ya da değiştirir.
func (e *Engine) Save(sid string, minutes int, action string) error {
	r := Rule{Minutes: minutes, Action: action}
	if !r.valid() {
		return ErrInvalid
	}
	list, err := e.o.Accounts()
	if err != nil {
		return err
	}
	e.mu.Lock()
	err = e.save(sid, r, list)
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (e *Engine) save(sid string, r Rule, list []Account) error {
	a := e.accounts[sid]
	if a == nil {
		i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid })
		if i < 0 {
			return ErrUnknown
		}
		a = newAccount(sid, list[i].Name)
	}
	if !slices.ContainsFunc(list, func(x Account) bool {
		o := e.accounts[x.SID]
		return x.Admin && x.SID != sid && (o == nil || len(o.rules) == 0)
	}) {
		return ErrNoOtherAdmin
	}
	fresh := len(a.rules) == 0
	if fresh {
		e.roll(a, e.o.Now().Round(0)) // sınırsızken takvimi izler
		a.zone = e.o.Zone()
	} else {
		r.SkipDay = a.rules[0].SkipDay
	}
	id, err := e.s.saveRule(a, r)
	if err != nil {
		return fmt.Errorf("sınır kaydedilemedi: %w", err)
	}
	r.ID = id
	a.rules = []Rule{r}
	e.accounts[sid] = a
	delete(a.warned, id)
	delete(a.told, id)
	return nil
}

// change hesabın kuralını bulur ve f'yi e.mu altında çalıştırır.
func (e *Engine) change(sid string, id int64, f func(*account, *Rule) error) error {
	e.mu.Lock()
	err := ErrUnknown
	if a := e.accounts[sid]; a != nil {
		if r := a.rule(id); r != nil {
			err = f(a, r)
		}
	}
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

// Remove sınırı kaldırır; sayaç sürer.
func (e *Engine) Remove(sid string, id int64) error {
	return e.change(sid, id, func(a *account, _ *Rule) error {
		if err := e.s.removeRule(id); err != nil {
			return err
		}
		a.rules = slices.DeleteFunc(a.rules, func(r Rule) bool { return r.ID == id })
		return nil
	})
}

// Skip kuralı bugünlük durdurur ("Bugün uygulama") ya da yeniden başlatır; ertesi gün
// kendiliğinden döner.
func (e *Engine) Skip(sid string, id int64, on bool) error {
	return e.change(sid, id, func(a *account, r *Rule) error {
		e.roll(a, e.o.Now().Round(0))
		next := *r
		next.SkipDay = ""
		if on {
			next.SkipDay = a.day
		}
		if _, err := e.s.saveRule(a, next); err != nil {
			return err
		}
		*r = next
		return nil
	})
}

// Align, saat geri alındıktan sonra sayılan günü ve dilimi bilgisayarınkine getirir. İleri
// günlerde sayılan süre kaybolmaz, bugüne eklenir.
func (e *Engine) Align(sid string) error {
	e.mu.Lock()
	err := func() error {
		a := e.accounts[sid]
		if a == nil || len(a.rules) == 0 {
			return ErrUnknown
		}
		zone := a.zone
		a.zone = e.o.Zone()
		d := e.today(a, e.o.Now().Round(0))
		if d == a.day {
			return e.s.saveAccount(a)
		}
		used, carry := a.used, d < a.day
		before, err := e.s.usage(sid, d)
		if err != nil {
			a.zone = zone
			return err
		}
		if !carry {
			used = 0
		}
		e.flush(a)
		for i := range a.rules {
			if a.rules[i].SkipDay == a.day && carry {
				a.rules[i].SkipDay = d
				if _, err := e.s.saveRule(a, a.rules[i]); err != nil {
					return err
				}
			}
		}
		a.day, a.used, a.ahead = d, before+used, false
		if err := e.s.flush(a); err != nil {
			a.pending = max(a.pending, 1) // sonraki yazmada yeniden denensin
			return err
		}
		return e.s.dropAfter(a.sid, d)
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}
