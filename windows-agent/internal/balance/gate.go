package balance

import (
	"cmp"
	"context"
	"errors"
	"slices"
	"strings"
	"time"
)

// İzinli ve engelli uygulamalar (5.6.8, ADR-0077). Öndeki uygulama hesapta kapalıysa ekran, o
// uygulama önde durduğu sürece kararır. Süre sınırından bağımsızdır.

// Listede olmayan uygulamanın durumu.
const (
	GateOpen  = "open"  // açılır; yalnız engellenenler kapalı
	GateAllow = "allow" // açılmaz; yalnız izin verilenler açık
)

// Uygulamanın listedeki yeri.
const (
	AppAllowed = "allow"
	AppBlocked = "block"
)

// maxGated bir hesabın listesindeki uygulama sayısıdır.
const maxGated = 200

// GatedApp, listedeki bir uygulamadır.
type GatedApp struct {
	App
	Rule string // AppAllowed ya da AppBlocked
}

// pass, ekranda parolayla verilen geçici izindir; servis yeniden başlayınca biter.
type pass struct {
	until time.Duration // Awake; 0: day boyunca
	day   string
}

// gated: hesapta kapalı uygulama olabilir.
func (a *account) gated() bool {
	return a.gate != GateOpen || len(a.homework) > 0 || slices.ContainsFunc(a.list, func(x GatedApp) bool { return x.Rule == AppBlocked })
}

// limited: hesapta süre sınırı, kapalı uygulama ya da zorunlu mola var.
func (a *account) limited() bool { return len(a.rules) > 0 || a.gated() || a.breaks.Force }

// listed öndeki uygulamanın listedeki yeridir; yoksa "". Yalnız asıl ada bakılır: tarayıcıdan
// kurulan uygulamanın satırı tarayıcıyı kapsamaz. Engel izinden önce gelir.
func (a *account) listed(front *App) (rule string) {
	for _, x := range a.list {
		if slices.Contains(front.Keys, x.Keys[0]) && rule != AppBlocked {
			rule = x.Rule
		}
	}
	return rule
}

// blocks: öndeki uygulama hesapta kapalı. Tanınmayan pencere ve masaüstü (nil) açıktır. Windows'un
// ve bu programın kendi pencereleri yalnız engellenince kapanır.
func (a *account) blocks(front *App, awake time.Duration) bool {
	if front == nil {
		return false
	}
	closed := false
	switch a.listed(front) {
	case AppBlocked:
		closed = true
	case AppAllowed:
	default:
		closed = (a.gate == GateAllow || a.gate == GateApprove && !a.isKnown(front)) && !front.System && a.exemptApp(front) == nil
	}
	return closed && !a.passed(front, awake)
}

// passed: uygulama ekranda parolayla geçici olarak açıldı.
func (a *account) passed(front *App, awake time.Duration) bool {
	p, ok := a.passes[front.Keys[0]]
	return ok && (p.until == 0 && p.day == a.day || p.until > awake)
}

// letIn öndeki kapalı uygulamayı d kadar, d 0 ise bugünlük açar.
func (e *Engine) letIn(a *account, app *App, d time.Duration) {
	p := pass{day: a.day}
	if d > 0 {
		p.until = e.o.Awake() + d
	}
	if a.passes == nil {
		a.passes = map[string]pass{}
	}
	a.passes[app.Keys[0]] = p
}

// SetGate listede olmayan uygulamaların açılıp açılmayacağını seçer. GateApprove seçilirken yüklü
// uygulamalar bilinenlere yazılır; liste okunamıyorsa ErrNoApp.
func (e *Engine) SetGate(ctx context.Context, sid, gate string) error {
	if gate != GateOpen && gate != GateAllow && gate != GateApprove {
		return ErrInvalid
	}
	var known []string
	if gate == GateApprove {
		var err error
		if known, err = e.installed(ctx); err != nil {
			return err
		}
	}
	return e.changeGate(sid, func(a *account, list []Account) error {
		if a.gate == gate {
			return nil
		}
		if gate != GateOpen {
			if err := e.canGate(a, list); err != nil {
				return err
			}
		}
		if gate == GateApprove {
			if err := e.s.saveKnown(sid, known); err != nil {
				return err
			}
			a.known = map[string]bool{}
			for _, k := range known {
				a.known[k] = true
			}
		}
		if gate == GateOpen {
			if err := e.dropWants(a, func(AppAsk) bool { return true }); err != nil {
				return err
			}
		}
		if err := e.s.saveGate(a, gate); err != nil {
			return err
		}
		a.gate = gate
		return nil
	})
}

// SetAppRule uygulamayı izinlilere ya da engellilere koyar; rule boşsa listeden çıkarır.
func (e *Engine) SetAppRule(ctx context.Context, sid, id, rule string) error {
	if rule != "" && rule != AppAllowed && rule != AppBlocked {
		return ErrInvalid
	}
	var app App
	if rule != "" {
		x, err := e.resolve(ctx, sid, id)
		if err != nil {
			return err
		}
		if !x.valid() {
			return ErrNoApp
		}
		app = App{Keys: x.Keys, Name: x.Name}
	}
	return e.changeGate(sid, func(a *account, list []Account) error {
		same := func(x GatedApp) bool { return x.Keys[0] == id }
		if rule == "" {
			if err := e.s.removeGated(sid, id); err != nil {
				return err
			}
			a.list = slices.DeleteFunc(a.list, same)
			return nil
		}
		if rule == AppBlocked {
			if err := e.canGate(a, list); err != nil {
				return err
			}
		}
		return e.putApp(a, GatedApp{app, rule})
	})
}

func byName(x, y GatedApp) int {
	return cmp.Or(strings.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name)), strings.Compare(x.Keys[0], y.Keys[0]))
}

// putApp uygulamayı listeye koyar; bekleyen izin isteği düşer. e.mu altında.
func (e *Engine) putApp(a *account, x GatedApp) error {
	i := slices.IndexFunc(a.list, func(y GatedApp) bool { return y.Keys[0] == x.Keys[0] })
	if i < 0 && len(a.list) >= maxGated {
		return ErrTooMany
	}
	if err := e.s.saveGated(a, x); err != nil {
		return err
	}
	if i >= 0 {
		a.list[i] = x
	} else {
		a.list = append(a.list, x)
		slices.SortFunc(a.list, byName)
	}
	delete(a.passes, x.Keys[0])
	return e.dropWants(a, func(q AppAsk) bool { return slices.Contains(q.Keys, x.Keys[0]) })
}

// canGate: kapalı uygulama konan hesap Yönetici Modu'nu açamaz; süre sınırıyla aynı koşul.
func (e *Engine) canGate(a *account, list []Account) error {
	if !a.shared && !a.kid && !e.otherAdmin(a.sid, list) {
		return ErrNoOtherAdmin
	}
	return nil
}

// changeGate hesabı bulur, yoksa Windows hesabını ekler ve f'yi e.mu altında çalıştırır.
func (e *Engine) changeGate(sid string, f func(*account, []Account) error) error {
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
		if err := f(a, list); err != nil {
			return err
		}
		e.accounts[sid] = a
		return nil
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (s store) saveGate(a *account, gate string) error {
	err := s.saveAccount(a)
	if err == nil {
		_, err = s.db.Exec(`UPDATE balance_accounts SET gate = ? WHERE sid = ?`, gate, a.sid)
	}
	return err
}

func (s store) saveGated(a *account, x GatedApp) error {
	if err := s.saveAccount(a); err != nil {
		return err
	}
	_, err := s.db.Exec(`INSERT INTO balance_gate (sid, app, name, keys, rule) VALUES (?, ?, ?, ?, ?)
		ON CONFLICT (sid, app) DO UPDATE SET name = excluded.name, keys = excluded.keys, rule = excluded.rule`,
		a.sid, x.Keys[0], x.Name, encodeKeys(x.Keys), x.Rule)
	return err
}

func (s store) removeGated(sid, app string) error {
	_, err := s.db.Exec(`DELETE FROM balance_gate WHERE sid = ? AND app = ?`, sid, app)
	return err
}

func (s store) loadGate(accounts map[string]*account) (err error) {
	rows, err := s.db.Query(`SELECT sid, app, name, keys, rule FROM balance_gate`)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var sid, app, name, keys, rule string
		if err := rows.Scan(&sid, &app, &name, &keys, &rule); err != nil {
			return err
		}
		if a := accounts[sid]; a != nil {
			a.list = append(a.list, GatedApp{App{Keys: decodeKeys(app, keys), Name: name}, rule})
		}
	}
	for _, a := range accounts {
		slices.SortFunc(a.list, byName)
	}
	return rows.Err()
}
