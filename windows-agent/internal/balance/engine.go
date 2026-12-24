package balance

import (
	"cmp"
	"context"
	"fmt"
	"io"
	"log/slog"
	"maps"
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
	// sleepGap'ten uzun uyku, uyanınca yeniden süre verir.
	sleepGap = 3 * time.Second
	// sleepWait: uyku bu sürede gelmezse ekran kilitlenir.
	sleepWait = 15 * time.Second
	// soundHold, sessiz sahnelerin sayacı durdurmaması içindir.
	soundHold = time.Minute
	// clockSlack'ten büyük saat değişikliği bildirilir.
	clockSlack = 2 * time.Minute
	callTime   = 3 * time.Second
	// shadeTime, karartma sürecinin açılması için de yeter.
	shadeTime = 8 * time.Second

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
	raw   bool  // yardımcı yanıt vermedi; uygulamayı SYSTEM süreci okudu
	App   *App  // öndeki uygulama; nil: masaüstü ya da tanınmıyor
	Shade bool  // öndeki karartma penceresi (parola yazılıyor): son uygulama sürer
	Ask   int64 // uyarıdaki düğmeyle ek süre istenen kural; 0: yok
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
	// Ek süre isteğinin yanıtı.
	NoticeGranted = "granted" // Left: eklenen süre
	NoticeDenied  = "denied"
	// Mola (ADR-0082). Left: molanın süresi.
	NoticeBreak     = "break"     // mola zamanı
	NoticeBreakSoon = "breakSoon" // In sonra zorunlu mola
	NoticeEyes      = "eyes"      // uzağa bak
)

// Notice, oturumdaki kişiye gösterilen uyarıdır.
type Notice struct {
	Kind   string
	Left   time.Duration // NoticeSoon: kalan süre
	Action string
	// In: eyleme kalan süre; eylem uyarıysa 0.
	In  time.Duration
	App string // sınırı dolan uygulama; boş: bilgisayarın tamamı
	// Ask doluysa uyarıda bu kural için ek süre istenebilir.
	Ask int64
	// Hours: uyarı kullanım saati içindir.
	Hours bool
}

// urgency: aynı anda birden çok uyarı çıkarsa en önemlisi gösterilir.
func (n Notice) urgency() int {
	u := 0
	if n.Kind == NoticeOver {
		u += 2
	}
	if n.Action != ActionWarn {
		u++
	}
	return u
}

// Shade, karartılan ekranda yazandır.
type Shade struct {
	App     string `json:"app"` // yalnız bu uygulama öndeyken; boş: bilgisayarın tamamı
	Minutes int    `json:"minutes"`
	Ask     string `json:"ask"`   // isteğin durumu; boş: istenmedi
	Hours   bool   `json:"hours"` // günlük sınır değil, kullanım saati
	Until   string `json:"until"` // Hours: yeniden ne zaman açılacağı
	// Password doluysa ekran parolayla açılır: PasswordParent ya da PasswordWindows; ikincide
	// Account parolası sorulan Windows hesabıdır.
	Password string `json:"password"`
	Account  string `json:"account"`
	// Paused: kural değil, telefondan ara verildi.
	Paused bool `json:"paused"`
	// Blocked: süre dolmadı, App bu hesapta kapalı; Ask izin isteğinindir, "closed": istenemez.
	Blocked bool `json:"blocked"`
	// Homework: Blocked, ama yalnız ödev saatinde; Until biteceği an.
	Homework bool `json:"homework"`
	// Break: zorunlu mola; Until biteceği saat.
	Break bool `json:"break"`
	// Lang: yazıların dili; ekran kararmışken değişirse yazı da değişir (ADR-0093).
	Lang string `json:"lang"`
	rule int64
}

// Olaylar (günlük ve yönetici bildirimi).
const (
	EventClock   = "clock"   // bilgisayarın saati beklenmedik değişti
	EventReached = "reached" // bir hesabın süresi doldu
	EventAsk     = "ask"     // ek süre istendi
	EventAskDone = "askDone" // istek yanıtlandı ya da düştü
	// Kararan ekran (ADR-0070).
	EventUnlock      = "unlock"      // parolayla açıldı; Action: seçim
	EventBadPassword = "badPassword" // ekranda yanlış parola
	EventChildOn     = "childOn"     // "Şimdi çocuk kullanıyor" açıldı
	EventShadeClosed = "shadeClosed" // karartma penceresi dışarıdan kapatıldı; yeniden açıldı
	// Koruma (ADR-0075).
	EventOff        = "off"        // servis Off kadar kapalı kaldı
	EventNewAccount = "newAccount" // sınırı olmayan yeni bir Windows hesabı açıldı
)

// Event, günlüğe yazılacak bir olaydır.
type Event struct {
	Kind    string
	Account string
	Kid     string // EventChildOn: seçili çocuk
	App     string
	Action  string
	Jump    time.Duration // EventClock: ileri +, geri -
	Ask     int64         // isteğin numarası
	Hours   bool          // kural kullanım saatleri
	Off     time.Duration // EventOff
	NewApp  bool          // EventAsk: süre değil, App için izin
	Task    string        // EventAsk: süre isteği değil, biten görev
	Again   bool          // EventAsk: servis yeniden başladı, istek duruyor
}

// Options bağımlılıklardır.
type Options struct {
	DB  *db.DB
	Log *slog.Logger

	Sessions func() ([]Session, error)
	// Activity: ok=false → bilinmiyor, oturum etkin sayılır ve son uygulama sürer.
	Activity func(ctx context.Context, session uint32) (a Activity, ok bool)
	// Resolve uygulama listesindeki kimliği çevirir; nil olabilir.
	Resolve func(ctx context.Context, id string) (App, error)
	// Installed yüklü uygulamaların kimlikleridir; nil olabilir.
	Installed func(ctx context.Context) ([]App, error)
	Notify    func(ctx context.Context, session uint32, n Notice) error
	Lock      func(ctx context.Context, session uint32) error
	// Front, yardımcı yanıt vermezken öndeki uygulamadır; nil olabilir.
	// shade: öndeki karartma penceresinin kendisi.
	Front func(ctx context.Context, session uint32) (a *App, shade, ok bool)
	// Shade ekranı karartır; v nil ise açar. Karartma sürdükçe her adımda çağrılır.
	// asked: karartma ekranındaki düğmeyle ek süre istendi.
	Shade func(ctx context.Context, session uint32, v *Shade) (asked bool, err error)
	// ShadeWait önceki yanıtı ekrana verir, orada parola yazılmasını ya da seçim yapılmasını
	// bekler; bir süre bir şey olmazsa boş döner. nil olabilir.
	ShadeWait func(ctx context.Context, session uint32, reply ShadeReply) (ShadeInput, error)
	// ShadeLost: ekran karartılmışken süreci dışarıdan kapatıldı (bir kez true döner). nil olabilir.
	ShadeLost func(session uint32) bool
	// Windows bir Windows yönetici hesabını doğrular ve SID'ini döner; hataları authz.ErrNotAdmin,
	// authz.ErrBlank ya da yanlış parola. nil olabilir.
	Windows func(account, password string) (sid string, err error)
	// Try, denemeyi key'in sayacıyla yapar (authz.Manager.Try); nil ise parola doğrulanamaz.
	Try func(key string, verify func() error) error
	// Paired: en az bir eşleşmiş cihaz var; nil: var sayılır.
	Paired func() bool
	Sleep  func() error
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

	// AsksPassword: Windows'un yönetici izni şifre soruyor; nil: bilinmiyor.
	AsksPassword func() bool

	Event   func(Event) // nil olabilir
	Changed func()      // durum değişti; nil olabilir
}

// live, ekrandaki bir oturumun kilitsiz geçen dönemidir.
type live struct {
	sid       string
	who       string // süresi işleyen hesap (Engine.who)
	locked    bool
	lastSound time.Duration // Awake; 0: yok
	app       *App          // son bilinen
	rules     map[int64]*stretch
	dimmed    bool // karartma istendi
	shaded    bool // ekran karartıldı: süre sayılmaz
	exempt    *App // öndeki uygulama sınıra sayılmıyor

	due        []int64       // karartan kurallar
	blocked    *App          // karartan kapalı uygulama
	pad        bool          // parola kutusu dinleniyor
	opener     string        // kutuda yazan Windows hesabı
	openUntil  time.Duration // Awake; parola doğru, seçim bu ana dek yapılabilir
	parent     bool          // "Ben kullanıyorum": kilide, uykuya ya da parentIdle'a dek sayılmaz
	parentSeen time.Duration // Awake; son dokunuş
	onBreak    bool          // karartan zorunlu mola
	lostTold   bool          // kapatma bu karartmada bildirildi
}

// stretch bir kuralın bu dönemdeki uyarısıdır. waited uyarıdan beri kuralın geçerli olduğu
// (uygulama kuralında: uygulamanın önde durduğu) süredir; başka uygulamaya geçip dönmek onu
// baştan başlatmaz.
type stretch struct {
	told    bool // bu dönemde uyarıldı
	waited  time.Duration
	over    bool          // dolduğu söylendi
	sleepAt time.Duration // uyku istendiğindeki waited; 0: istenmedi
}

// Engine süreyi sayar ve kuralları uygular.
type Engine struct {
	o Options
	s store

	mu          sync.Mutex
	accounts    map[string]*account
	live        map[uint32]*live
	apps        map[string]App // görülen uygulamalar
	holidays    calendar
	categorized []Categorized
	askedAt     map[int64]time.Duration // kural → son yanıtın Awake zamanı
	gone        []int64                 // düşen istekler; tick duyurur
	parent      parentSecret
	rounds      int // yeni parolanın PBKDF2 turu

	// yalnız tick
	started                      bool
	lastWall                     time.Time
	lastUp, lastAwake, lastFlush time.Duration
	lastBeat                     time.Duration
	sessions                     []Session

	kick chan struct{} // değişiklik hemen uygulansın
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
	apps, err := s.loadApps()
	if err != nil {
		return nil, err
	}
	secret, err := s.loadParent()
	if err != nil {
		return nil, err
	}
	holidays, err := s.loadHolidays()
	if err != nil {
		return nil, err
	}
	categorized, err := s.loadCategories()
	if err != nil {
		return nil, err
	}
	return &Engine{o: o, s: s, holidays: holidays, categorized: categorized, parent: secret, rounds: kdfRounds, accounts: acc, live: map[uint32]*live{}, apps: apps, askedAt: map[int64]time.Duration{}, kick: make(chan struct{}, 1)}, nil
}

// SetHooks bildirimleri sonradan bağlar; Run'dan önce çağrılmalıdır.
func (e *Engine) SetHooks(event func(Event), changed func()) { e.o.Event, e.o.Changed = event, changed }

// Run ctx bitene dek sayar; biterken kalanı yazar.
func (e *Engine) Run(ctx context.Context) {
	t := time.NewTicker(tickEvery)
	defer t.Stop()
	e.resend()
	for {
		e.tick(ctx)
		select {
		case <-ctx.Done():
			e.mu.Lock()
			e.flushAll()
			e.mu.Unlock()
			return
		case <-t.C:
		case <-e.kick:
		}
	}
}

func (e *Engine) changed() {
	select {
	case e.kick <- struct{}{}:
	default:
	}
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
		if step > maxStep || (up-e.lastUp)-step > sleepGap {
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
	e.guard(beat{wall, up, awake}, !e.started)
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
			if a.App != nil && !a.App.valid() {
				a.App = nil
			}
			activity[s.ID] = a
		} else if a, ok := e.fallback(ctx, s); ok {
			activity[s.ID] = a
		}
		cancel()
	}

	for _, s := range e.sessions {
		if id := activity[s.ID].Ask; id != 0 {
			e.askFrom(s.SID, id)
		}
	}

	e.mu.Lock()
	effects, changed := e.count(wall, up, awake, step, woke, activity)
	if awake-e.lastFlush >= flushEvery {
		e.lastFlush = awake
		e.flushAll()
	}
	gone := e.gone
	e.gone = nil
	e.mu.Unlock()
	for _, id := range gone {
		e.event(Event{Kind: EventAskDone, Ask: id})
	}
	for _, f := range effects {
		f(ctx)
	}
	if changed {
		e.changed()
	}
}

// fallback, yardımcı yanıt vermezken uygulama sınırı olan hesabın öndeki uygulamasını SYSTEM
// yetkili süreçten okur. Oturum etkin sayılır.
func (e *Engine) fallback(ctx context.Context, s Session) (Activity, bool) {
	e.mu.Lock()
	a := e.who(s.SID)
	need := e.o.Front != nil && a != nil && (a.gated() || slices.ContainsFunc(a.rules, func(r Rule) bool { return !r.whole() }))
	e.mu.Unlock()
	if !need {
		return Activity{}, false
	}
	c, cancel := context.WithTimeout(ctx, shadeTime)
	defer cancel()
	app, shade, ok := e.o.Front(c, s.ID)
	if !ok {
		return Activity{}, false
	}
	if app != nil && !app.valid() {
		app = nil
	}
	if app != nil { // bu süreç uygulama listesini bilmez; daha önce görülen ad ve kimlik korunur
		e.mu.Lock()
		if _, ok := e.apps[app.Keys[0]]; !ok {
			for _, k := range slices.Sorted(maps.Keys(e.apps)) {
				if slices.ContainsFunc(app.Keys, func(x string) bool { return slices.Contains(e.apps[k].Keys, x) }) {
					known := e.apps[k]
					known.System = app.System
					app = &known
					break
				}
			}
		} else {
			known := e.apps[app.Keys[0]]
			known.System = app.System
			app = &known
		}
		e.mu.Unlock()
	}
	return Activity{App: app, Shade: shade, Sound: true, raw: true}, true
}

// count bir adımı sayar ve yapılacakları döner. e.mu altında çağrılır.
func (e *Engine) count(wall time.Time, up, awake, step time.Duration, woke bool, activity map[uint32]Activity) (effects []func(context.Context), changed bool) {
	counted, present := map[string]bool{}, map[uint32]bool{}
	resting := map[string]time.Duration{} // hesabın molasının kalanı
	for _, s := range e.sessions {
		present[s.ID] = true
		w := e.accounts[s.SID] // Windows hesabı; süre a'ya işler
		if w == nil {
			w = newAccount(s.SID, s.Name)
			e.accounts[s.SID] = w
		}
		if s.Name != "" {
			w.name = s.Name
		}
		a := e.who(s.SID)
		if a != w && e.roll(w, wall) {
			changed = true
		}
		if ahead := a.ahead; e.roll(a, wall) || ahead != a.ahead {
			changed = true
		}
		if a.paused && !a.pausable() { // ortak hesap kapandı ya da sınırı kalktı: ekranı açacak parola yok
			if err := e.setPaused(a, false); err != nil {
				e.o.Log.Warn("ara bitirilemedi", "err", err)
				a.paused = false
			}
			changed = true
		}
		l, first := e.live[s.ID], false
		if l == nil || l.sid != s.SID {
			l, first = &live{sid: s.SID, rules: map[int64]*stretch{}}, true
			e.live[s.ID] = l
		}
		if l.who != a.sid { // başka çocuk: uyarılar baştan
			l.who, l.rules = a.sid, map[int64]*stretch{}
		}
		if s.Locked {
			changed = changed || l.parent
			l.locked, l.exempt, l.parent, l.openUntil = true, nil, false, 0
			if l.dimmed {
				l.dimmed, l.shaded = false, false
				effects = append(effects, func(ctx context.Context) { e.shade(ctx, s.ID, s.SID, nil) })
			}
			continue
		}
		if l.locked || woke {
			l.rules = map[int64]*stretch{}
			changed = changed || l.parent
			l.parent, l.openUntil = false, 0
		}
		l.locked = false
		act, known := activity[s.ID]
		if known {
			if act.Shade {
				act.App = l.app
			}
			l.app = act.App
		} else {
			act.Sound = true // bilinmiyor: etkin
		}
		if act.Sound {
			l.lastSound = awake
		}
		l.app = e.tag(l.app)
		// Yardımcı yanıt vermezken istisna tanınmaz: onu kapatmak süreyi serbest bırakmasın.
		l.exempt = nil
		if known && !act.raw {
			l.exempt = a.exemptApp(act.App)
		}
		free := w.parentUses()
		if l.parent && !free {
			// Yardımcı yanıt vermiyorsa dokunma sayılmaz: onu kapatmak bu hâli uzatmasın.
			if known && !act.raw && (act.Idle < idleAfter || act.Sound) {
				l.parentSeen = awake
			}
			if free = awake-l.parentSeen < parentIdle; !free {
				l.parent, changed = false, true
			}
		}
		if free { // ebeveyn kullanıyor: sayılmaz, sınır uygulanmaz
			l.rules = map[int64]*stretch{}
			if l.dimmed {
				l.dimmed, l.shaded = false, false
				effects = append(effects, func(ctx context.Context) { e.shade(ctx, s.ID, s.SID, nil) })
			}
			continue
		}
		active := act.Idle < idleAfter || l.lastSound > 0 && awake-l.lastSound < soundHold
		if active && !first && !l.shaded && !counted[a.sid] {
			counted[a.sid] = true
			if l.exempt == nil {
				a.used += step
			}
			a.pending += step
			a.countApp(l.app, step)
			e.seen(l.app)
		}
		var notice *Notice
		lock, sleep := false, false
		var dim *Shade
		l.due = nil
		for _, r := range a.ordered() {
			if l.exempt != nil || !r.whole() && !r.matches(l.app) {
				continue // uygulama kuralı yalnız uygulama öndeyken
			}
			v := e.judge(a, r, wall)
			n, x, act := a.apply(r, v, l, step)
			if n != nil && (notice == nil || n.urgency() > notice.urgency()) {
				notice = n
			}
			if x != nil {
				changed = true
				effects = append(effects, func(context.Context) { e.event(*x) })
			}
			switch {
			case !act:
			case r.Action == ActionLock:
				lock = true
			case r.Action == ActionDim:
				l.due = append(l.due, r.ID)
				if dim == nil {
					dim = &Shade{App: r.App.Name, Minutes: v.Today, Ask: a.asks[r.ID].State, Hours: r.hours(), rule: r.ID}
					if dim.Hours {
						dim.Until = openText(e.local(a, wall), v.Until)
					}
					e.padFor(w, dim)
				}
			case r.Action == ActionSleep:
				st := l.rules[r.ID]
				if st.sleepAt == 0 {
					sleep, st.sleepAt = true, st.waited
				} else if st.waited-st.sleepAt >= sleepWait {
					lock = true // uyku gelmedi
				}
			}
		}
		l.blocked = nil
		if a.blocks(l.app, awake) && (dim == nil || dim.App != "") {
			dim, l.due, l.blocked = a.appShade(l.app), nil, l.app
			e.padFor(w, dim)
		} else if h := e.homeworkState(a, wall); h.On && a.distracts(l.app, awake) && (dim == nil || dim.App != "") {
			dim, l.due, l.blocked = &Shade{App: l.app.Name, Blocked: true, Homework: true, Ask: appClosed, Until: openText(e.local(a, wall), h.Until)}, nil, l.app
			e.padFor(w, dim)
		}
		l.onBreak = false
		left, seen := resting[a.sid]
		if !seen {
			var n *Notice
			present := !first && !l.shaded && (act.Idle < away || act.Sound)
			left, n = a.breathe(present, up, step, known && dim == nil && notice == nil && a.reply == nil && !a.paused)
			resting[a.sid] = left
			if n != nil {
				notice = n
			}
		}
		if left > 0 && (dim == nil || dim.App != "") {
			dim, l.due, l.blocked = &Shade{Break: true, Ask: appClosed, Until: e.local(a, wall.Add(left)).Format("15:04")}, nil, nil
			l.onBreak = true
			e.padFor(w, dim)
		}
		if a.paused {
			l.onBreak = false
			dim, l.due, l.blocked = &Shade{Paused: true}, nil, nil
			lock, sleep, notice = false, false, nil
			e.padFor(w, dim)
		}
		if dim != nil || l.dimmed {
			l.dimmed = dim != nil
			l.shaded = l.shaded && l.dimmed
			if !l.dimmed {
				l.openUntil, l.opener, l.lostTold = 0, "", false
			}
			effects = append(effects, func(ctx context.Context) { e.shade(ctx, s.ID, s.SID, dim) })
		}
		if dim != nil && dim.Ask != AskPending {
			a.reply = nil // yanıt karartma ekranında yazıyor
		}
		if notice == nil && known && dim == nil && a.reply != nil {
			notice, a.reply = a.reply, nil
		}
		switch {
		case lock:
			effects = append(effects, func(ctx context.Context) { e.lock(ctx, s.ID) })
		case sleep:
			effects = append(effects, func(ctx context.Context) { e.sleep(ctx, s.ID) })
		case notice != nil:
			effects = append(effects, func(ctx context.Context) { e.notify(ctx, s.ID, *notice) })
		}
	}
	for id, l := range e.live {
		if !present[id] {
			if l.dimmed {
				effects = append(effects, func(ctx context.Context) { e.shade(ctx, id, "", nil) })
			}
			delete(e.live, id)
		}
	}
	return effects, changed
}

func (e *Engine) notify(ctx context.Context, session uint32, n Notice) {
	c, cancel := context.WithTimeout(ctx, callTime)
	defer cancel()
	if err := e.o.Notify(c, session, n); err != nil {
		e.o.Log.Warn("süre uyarısı gösterilemedi", "err", err)
	}
}

// seen uygulamanın adını saklar; kullanım listesi ve sınır koyma bunu kullanır.
func (e *Engine) seen(a *App) {
	if a == nil {
		return
	}
	if old, ok := e.apps[a.Keys[0]]; ok && old.Name == a.Name && slices.Equal(old.Keys, a.Keys) {
		return
	}
	x := *a
	x.Category, x.System = "", false // yalnız öndeki uygulamanındır
	e.apps[x.Keys[0]] = x
	if err := e.s.saveApp(*a); err != nil {
		e.o.Log.Warn("uygulama adı yazılamadı", "err", err)
	}
}

// apply geçerli bir kuralın uyarısını ve olayını seçer; act: eylemin zamanı geldi. e.mu altında
// çağrılır.
func (a *account) apply(r Rule, v Verdict, l *live, step time.Duration) (n *Notice, x *Event, act bool) {
	period := a.day // bir kez uyarılan dönem; kullanım saati bir günde birkaç kez dolabilir
	if r.hours() {
		period = v.Until.Format(time.RFC3339)
	}
	st := l.rules[r.ID]
	if st == nil {
		st = &stretch{}
		l.rules[r.ID] = st
	}
	soon := &Notice{Kind: NoticeSoon, Left: v.Remaining, Action: r.Action, App: r.App.Name, Hours: r.hours(), Ask: a.askable(r.ID)}
	switch {
	case v.Skipped || v.Off || v.Remaining > earlyWarning:
		*st = stretch{}
		return nil, nil, false
	case v.Remaining > Grace:
		*st = stretch{}
		if a.warned[r.ID] == period {
			return nil, nil, false
		}
		a.warned[r.ID] = period
		return soon, nil, false
	}
	if st.told {
		st.waited += step
	}
	first := !st.told
	st.told = true
	if !v.Over {
		if !first {
			return nil, nil, false
		}
		a.warned[r.ID] = period
		return soon, nil, false
	}
	if a.told[r.ID] != period {
		a.told[r.ID] = period
		x = &Event{Kind: EventReached, Account: a.name, App: r.App.Name, Hours: r.hours(), Action: r.Action}
	}
	due := max(Grace-st.waited, 0)
	if r.Action != ActionWarn && due == 0 {
		return nil, x, true
	}
	if !st.over {
		st.over = true
		n = &Notice{Kind: NoticeOver, Action: r.Action, App: r.App.Name, Hours: r.hours(), Ask: a.askable(r.ID)}
		if r.Action != ActionWarn {
			n.In = due
		}
	}
	return n, x, false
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

// shade ekranı karartır ya da açar; karartılamazsa kilitler.
func (e *Engine) shade(ctx context.Context, session uint32, sid string, v *Shade) {
	c, cancel := context.WithTimeout(ctx, shadeTime)
	defer cancel()
	if v != nil && v.Password == PasswordWindows {
		v.Account = e.openerName(session)
	}
	asked, err := e.o.Shade(c, session, v)
	lost := e.o.ShadeLost != nil && e.o.ShadeLost(session)
	if v == nil {
		if err != nil {
			e.o.Log.Warn("karartma kaldırılamadı", "err", err)
		}
		return
	}
	name := ""
	e.mu.Lock()
	if l := e.live[session]; l != nil {
		l.shaded = err == nil
		if lost = lost && !l.lostTold; lost {
			l.lostTold = true
			if a := e.who(l.sid); a != nil {
				name = a.name
			}
		}
	}
	e.mu.Unlock()
	if lost && name != "" {
		e.event(Event{Kind: EventShadeClosed, Account: name, App: v.App})
	}
	if err != nil {
		e.o.Log.Warn("ekran karartılamadı; kilitleniyor", "err", err)
		e.lock(ctx, session)
		return
	}
	switch {
	case !asked || v.Homework || v.Break || v.Paused: // istenecek bir şey yok
	case v.Blocked:
		e.askApp(session)
	default:
		e.askFrom(sid, v.rule)
	}
	if v.Password != "" {
		e.pad(ctx, session)
	}
}

// sleep bilgisayarı uyutur; uyutulamazsa ekranı kilitler.
func (e *Engine) sleep(ctx context.Context, session uint32) {
	if err := e.o.Sleep(); err != nil {
		e.o.Log.Warn("bilgisayar uyutulamadı; ekran kilitleniyor", "err", err)
		e.lock(ctx, session)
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
func (e *Engine) today(a *account, t time.Time) string { return e.local(a, t).Format(dayFormat) }

// local, hesabın diliminde t anının duvar saatidir (UTC gibi yazılır).
func (e *Engine) local(a *account, t time.Time) time.Time {
	zone := a.zone
	if len(a.rules) == 0 && len(a.homework) == 0 || zone == "" {
		zone = e.o.Zone()
	}
	off, ok := e.o.Offset(zone, t)
	if !ok {
		off, _ = e.o.Offset(e.o.Zone(), t)
	}
	return t.UTC().Add(time.Duration(off) * time.Second)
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
	e.flushAll() // purge yazılmamış uygulamanın adını silmesin
	used, err := e.s.usage(a.sid, d)
	if err != nil {
		e.o.Log.Error("kullanım okunamadı", "err", err)
	}
	apps, err := e.s.appUsage(a.sid, d)
	if err != nil {
		e.o.Log.Error("uygulama kullanımı okunamadı", "err", err)
	}
	a.day, a.used, a.pending, a.ahead = d, used, 0, false
	a.apps, a.dirty = apps, map[string]bool{}
	e.dropAsks(a)
	if err := e.setPaused(a, false); err != nil { // ara gün değişince biter; unutulursa ekran kapalı kalmasın
		e.o.Log.Warn("ara bitirilemedi", "err", err)
	}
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
	clear(a.dirty)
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
		if a.limited() {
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
	return a != nil && (a.limited() || a.profile != "")
}

// RuleState, kural ve bugünkü sonucudur.
type RuleState struct {
	Rule
	Verdict
	Ask    *Ask          // bugünkü son istek; nil: yok
	Exempt bool          // uygulama kuralı: uygulama sınıra sayılmıyor
	Used   time.Duration // günlük sınırın saydığı
}

// AccountState, bir hesabın bugünkü durumudur.
type AccountState struct {
	Account
	Current  bool // şu an ekranda
	Day      string
	Used     time.Duration
	Ahead    bool        // saat geri alınmış; gün ilerlemesini bekliyor
	Zone     string      // sınırı varsa saklanan dilim
	Rules    []RuleState // günlük sınırlar; kullanım saati Hours'tadır
	Hours    *RuleState
	Exempt   []App // sınıra sayılmayan uygulamalar
	Shared   bool  // ortak hesap (ADR-0070)
	Child    ChildMode
	Kid      bool   // çocuk profili
	Age      string // Kid: yaş aralığı
	Profile  string // Windows hesabının bağlı olduğu çocuk
	Paused   bool   // telefondan ara verildi
	Gate     string // GateOpen ya da GateAllow
	Gated    []GatedApp
	Homework HomeworkState
	Breaks   Breaks
	Wants    []AppAsk // bekleyen uygulama izni istekleri
	Tasks    []Task
	Limited  bool // süre sınırı ya da kapalı uygulaması var
	Own      bool // ekrandaki kişinin: süresi şu an buraya işler
	Now      Now
	Apps     []AppUse // bugün kullanılanlar, çoktan aza
}

// AppUse, bir uygulamanın bugünkü süresidir.
type AppUse struct {
	ID, Name string
	Used     time.Duration
	Category string // "": yok
}

// maxApps, yanıttaki uygulama sayısıdır.
const maxApps = 50

// used, hesabın uygulamalarını çoktan aza döner. Aynı kuralın adları tek satırdır. e.mu altında.
func (e *Engine) used(a *account) []AppUse {
	out := e.useList(a, a.apps)
	return out[:min(len(out), maxApps)]
}

// useList süreleri uygulamalara toplar, çoktan aza. e.mu altında.
func (e *Engine) useList(a *account, apps map[string]time.Duration) []AppUse {
	sum := map[string]time.Duration{}
	for k, d := range apps {
		for _, r := range a.rules {
			if slices.Contains(r.App.Keys, k) {
				k = r.App.Keys[0]
				break
			}
		}
		sum[k] += d
	}
	out := make([]AppUse, 0, len(sum))
	for k, d := range sum {
		if d < time.Second {
			continue
		}
		name := e.apps[k].Name
		for _, r := range a.rules {
			if !r.whole() && r.App.Keys[0] == k {
				name = r.App.Name
			}
		}
		cat := e.categoryOf(e.appOf(a, k))
		if name == "" {
			name = k
		}
		out = append(out, AppUse{k, name, d, cat})
	}
	slices.SortFunc(out, func(x, y AppUse) int {
		if c := cmp.Compare(y.Used, x.Used); c != 0 {
			return c
		}
		return cmp.Compare(x.ID, y.ID)
	})
	return out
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
	current, own := map[string]bool{}, map[string]bool{}
	for _, l := range e.live {
		current[l.sid] = true
		if a := e.who(l.sid); a != nil {
			current[a.sid], own[a.sid] = true, true
		} else {
			own[l.sid] = true
		}
	}
	known := map[string]bool{}
	for _, x := range list {
		known[x.SID] = true
	}
	for sid, a := range e.accounts { // yerel olmayan hesap ya da sonradan kapatılan
		if !known[sid] && (a.kid || current[sid] || a.limited()) {
			list = append(list, Account{SID: sid, Name: a.name})
		}
	}
	out := make([]AccountState, 0, len(list))
	for _, x := range list {
		st := AccountState{Account: x, Current: current[x.SID], Own: own[x.SID]}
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
		if len(a.rules) > 0 || len(a.homework) > 0 {
			st.Zone = a.zone
		}
		var front *App // Now için
		var exempt *App
		parent := false
		for _, l := range e.live {
			if who := e.who(l.sid); !l.locked && (l.sid == x.SID || who == a) {
				front, exempt, parent = l.app, l.exempt, parent || l.parent
			}
		}
		var valid []RuleState
		for _, r := range a.ordered() {
			x := RuleState{Rule: r, Verdict: e.judge(a, r, now), Exempt: a.exemptApp(&r.App) != nil}
			if r.ExtraDay != a.day {
				x.Extra = 0
			}
			if q, ok := a.asks[r.ID]; ok {
				x.Ask = &q
			}
			if r.whole() || r.matches(front) {
				valid = append(valid, x)
			}
			if r.hours() {
				st.Hours = &x
			} else {
				x.Used = e.usedFor(a, r)
				st.Rules = append(st.Rules, x)
			}
		}
		st.Now, st.Exempt, st.Shared = decide(valid, exempt), slices.Clone(a.exempt), a.shared
		st.Kid, st.Age, st.Profile = a.kid, a.age, a.profile
		if a.shared {
			st.Child = a.child
		}
		st.Homework = e.homeworkState(a, now)
		if a.blocks(front, e.o.Awake()) && !(st.Now.Over && st.Now.App == "") {
			st.Now = Now{Reason: NowBlocked, App: front.Name}
		} else if st.Homework.On && a.distracts(front, e.o.Awake()) && !(st.Now.Over && st.Now.App == "") {
			st.Now = Now{Reason: NowHomework, App: front.Name}
		}
		if st.Breaks = a.breaks; st.Own && a.rest.until > e.o.Uptime() && !(st.Now.Over && st.Now.App == "") {
			st.Now = Now{Reason: NowBreak}
		}
		st.Gate, st.Gated, st.Limited = a.gate, slices.Clone(a.list), a.limited()
		st.Wants = slices.Clone(a.wants)
		for _, t := range a.tasks {
			st.Tasks = append(st.Tasks, t.today(a.day))
		}
		if parent || a.parentUses() {
			st.Now = Now{Reason: NowParent}
		} else if e.who(x.SID) != a && a.profile != "" {
			st.Now = Now{Reason: NowNone} // sınırlar profilden
		} else if a.paused {
			st.Now = Now{Reason: NowPaused}
		}
		st.Paused = a.paused
		st.Apps = e.used(a)
		out = append(out, st)
	}
	slices.SortStableFunc(out, func(x, y AccountState) int {
		if x.Current != y.Current {
			if x.Current {
				return -1
			}
			return 1
		}
		if x.Kid != y.Kid { // ekrandaki hesabın yerine süresi işleyen çocuk
			if x.Kid {
				return -1
			}
			return 1
		}
		return strings.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name))
	})
	return out, nil
}

// Save hesabın günlük sınırını koyar ya da değiştirir. app boşsa sınır bilgisayarın tamamınadır;
// değilse bugün kullanılan bir uygulama, var olan bir kuralın uygulaması ya da uygulama
// listesindeki bir kimliktir.
func (e *Engine) Save(ctx context.Context, sid, app string, minutes int, action string) error {
	return e.SaveLimit(ctx, sid, app, minutes, action, LimitDays{})
}

// LimitDays, sınırın güne göre ayarlarıdır; nil alan değişmez.
type LimitDays struct {
	Off     *Days       // uygulanmadığı günler
	Minutes *DayMinutes // günlerin kendi süresi
}

// SaveLimit, Save gibidir; günlere göre ayarları da koyar.
func (e *Engine) SaveLimit(ctx context.Context, sid, app string, minutes int, action string, days LimitDays) error {
	r := Rule{Minutes: minutes, Action: action}
	if x, ok := categoryApp(app); ok {
		r.App = x
	} else if app != "" {
		x, err := e.resolve(ctx, sid, app)
		if err != nil {
			return err
		}
		r.App = x
	}
	return e.saveRule(sid, r, days)
}

func (e *Engine) saveRule(sid string, r Rule, days LimitDays) error {
	if days.Off != nil {
		r.OffDays = *days.Off
	}
	if days.Minutes != nil {
		r.DayMinutes = *days.Minutes
	}
	if !r.valid() {
		return ErrInvalid
	}
	list, err := e.o.Accounts()
	if err != nil {
		return err
	}
	e.mu.Lock()
	err = e.save(sid, r, days, list)
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (e *Engine) resolve(ctx context.Context, sid, id string) (App, error) {
	if _, ok := categoryApp(id); ok { // yalnız SaveLimit kabul eder
		return App{}, ErrNoApp
	}
	e.mu.Lock()
	known, ok := e.apps[id]
	if a := e.accounts[sid]; a != nil {
		for _, r := range a.rules {
			if !r.whole() && r.App.Keys[0] == id {
				known, ok = r.App, true
			}
		}
	}
	e.mu.Unlock()
	if ok {
		return known, nil
	}
	if e.o.Resolve == nil {
		return App{}, ErrNoApp
	}
	c, cancel := context.WithTimeout(ctx, callTime)
	defer cancel()
	a, err := e.o.Resolve(c, id)
	if err != nil {
		e.o.Log.Info("sınır konacak uygulama bulunamadı", "err", err)
		return App{}, ErrNoApp
	}
	return a, nil
}

func (e *Engine) save(sid string, r Rule, days LimitDays, list []Account) error {
	a := e.accounts[sid]
	if a == nil {
		i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid })
		if i < 0 {
			return ErrUnknown
		}
		a = newAccount(sid, list[i].Name)
	}
	if !a.shared && !a.kid && !e.otherAdmin(sid, list) {
		return ErrNoOtherAdmin
	}
	if (a.shared || a.kid) && r.Action != ActionWarn && r.Action != ActionDim {
		return ErrSharedAction
	}
	fresh := len(a.rules) == 0
	if fresh {
		e.roll(a, e.o.Now().Round(0)) // sınırsızken takvimi izler
		a.zone = e.o.Zone()
	}
	// Aynı uygulama başka adından seçilmiş olabilir: ikinci kural açılmaz, var olan değişir.
	old := slices.IndexFunc(a.rules, func(x Rule) bool {
		return r.whole() && x.whole() && r.hours() == x.hours() || r.Category() == x.Category() && x.matches(&r.App)
	})
	if old >= 0 {
		r.SkipDay, r.Extra, r.ExtraDay, r.ExtraUntil = a.rules[old].SkipDay, a.rules[old].Extra, a.rules[old].ExtraDay, a.rules[old].ExtraUntil
		if days.Off == nil {
			r.OffDays = a.rules[old].OffDays
		}
		if days.Minutes == nil {
			r.DayMinutes = a.rules[old].DayMinutes
		}
		if !r.whole() {
			r.App = merge(a.rules[old].App, r.App)
		}
	} else if len(a.rules) >= maxRules {
		return ErrTooMany
	}
	id, err := e.s.saveRule(a, r)
	if err != nil {
		return fmt.Errorf("sınır kaydedilemedi: %w", err)
	}
	r.ID = id
	if old >= 0 {
		a.rules[old] = r
	} else {
		a.rules = append(a.rules, r)
	}
	e.accounts[sid] = a
	delete(a.warned, id)
	delete(a.told, id)
	return nil
}

// merge adları birleştirir; sürenin yazıldığı ad değişmez.
func merge(old, add App) App {
	keys := slices.Clone(old.Keys)
	for _, k := range add.Keys {
		if !slices.Contains(keys, k) && len(keys) < 16 {
			keys = append(keys, k)
		}
	}
	return App{Keys: keys, Name: add.Name}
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
		if a.asks[id].State == AskPending {
			e.gone = append(e.gone, a.asks[id].ID)
		}
		delete(a.asks, id)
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
		if a == nil || len(a.rules) == 0 && len(a.homework) == 0 {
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
		apps, err := e.s.appUsage(sid, d)
		if err != nil {
			a.zone = zone
			return err
		}
		if !carry {
			used = 0
		}
		e.flush(a)
		for i := range a.rules {
			r := &a.rules[i]
			if !r.ExtraUntil.IsZero() { // saatle ölçülen ek süre yanlış saate göreydi
				r.ExtraUntil = time.Time{}
				if _, err := e.s.saveRule(a, *r); err != nil {
					return err
				}
			}
			if carry && (r.SkipDay == a.day || r.ExtraDay == a.day) {
				if r.SkipDay == a.day {
					r.SkipDay = d
				}
				if r.ExtraDay == a.day {
					r.ExtraDay = d
				}
				if _, err := e.s.saveRule(a, a.rules[i]); err != nil {
					return err
				}
			}
		}
		dirty := map[string]bool{}
		if carry {
			for k, v := range a.apps {
				apps[k] += v
				dirty[k] = true
			}
		}
		a.day, a.used, a.ahead = d, before+used, false
		a.apps, a.dirty = apps, dirty
		if carry {
			for id, q := range a.asks {
				q.Day = d
				a.asks[id] = q
			}
			if err := e.s.moveAsks(a.sid, d); err != nil {
				return err
			}
		} else {
			e.dropAsks(a)
		}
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
