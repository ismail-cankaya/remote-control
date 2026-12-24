package balance

// "Şimdi çocuk kullanıyor" (5.6.2, ADR-0071). Ortak hesapta ebeveynin süresi sayılmasın istenirse
// süre yalnız çocuk kullanırken işler. Açmak kısıttır, herkes yapabilir; kapatmak parola ister.

// ChildMode, ortak hesapta sürenin ne zaman işlediğidir.
type ChildMode int

const (
	ChildAlways ChildMode = iota // hep işler
	ChildOff                     // ebeveyn kullanıyor: işlemez, sınırlar uygulanmaz
	ChildOn                      // çocuk kullanıyor
)

// parentUses: süre bu hesapta şu an işlemiyor.
func (a *account) parentUses() bool { return a.shared && a.child == ChildOff }

// SetChildOnly sürenin yalnız çocuk kullanırken işlemesini açar ya da kapatır. Açılınca ebeveyn
// kullanıyor sayılır.
func (e *Engine) SetChildOnly(sid string, on bool) error {
	return e.setChild(sid, func(a *account) (ChildMode, error) {
		switch {
		case !on:
			return ChildAlways, nil
		case a.child == ChildAlways:
			return ChildOff, nil
		}
		return a.child, nil
	})
}

// SetChild "Şimdi çocuk kullanıyor"u açar ya da kapatır; kapatmanın yetkisini çağıran denetler.
// sid boşsa ekrandaki hesaptır. kid doluysa kullanan çocuktur; boşsa son seçilen kalır.
func (e *Engine) SetChild(sid string, on bool, kid string, admin bool) error {
	return e.setChild(sid, func(a *account) (ChildMode, error) {
		switch {
		case a.child == ChildAlways:
			return 0, ErrInvalid
		case on:
			return ChildOn, e.pickKid(a, kid, admin)
		}
		return ChildOff, nil
	})
}

func (e *Engine) setChild(sid string, f func(*account) (ChildMode, error)) error {
	var x *Event
	e.mu.Lock()
	err := func() error {
		if sid == "" {
			sid = e.childAccount()
		}
		a := e.accounts[sid]
		if a == nil || !a.shared {
			return ErrUnknown
		}
		was := a.profile
		next, err := f(a)
		if err != nil || next == a.child && was == a.profile {
			return err
		}
		if err := e.s.saveChild(sid, next); err != nil {
			return err
		}
		if next == ChildOn {
			x = &Event{Kind: EventChildOn, Account: a.name, Kid: e.kidOf(a)}
		}
		e.childChanged(a, next)
		return nil
	}()
	e.mu.Unlock()
	if err != nil {
		return err
	}
	if x != nil {
		e.event(*x)
	}
	e.changed()
	return nil
}

// childAccount, "Şimdi çocuk kullanıyor"u olan ekrandaki hesaptır. e.mu altında çağrılır.
func (e *Engine) childAccount() string {
	for _, l := range e.live {
		if a := e.accounts[l.sid]; a != nil && a.shared && a.child != ChildAlways {
			return l.sid
		}
	}
	return ""
}

// childChanged yeni durumu uygular; çocuk için uyarılar baştan başlar. e.mu altında çağrılır.
func (e *Engine) childChanged(a *account, next ChildMode) {
	a.child = next
	for _, l := range e.live {
		if l.sid == a.sid {
			l.parent, l.rules = false, map[int64]*stretch{}
		}
	}
}

// Child, hesabın durumudur.
func (e *Engine) Child(sid string) ChildMode {
	e.mu.Lock()
	defer e.mu.Unlock()
	if a := e.accounts[sid]; a != nil && a.shared {
		return a.child
	}
	return ChildAlways
}

func (s store) saveChild(sid string, m ChildMode) error {
	_, err := s.db.Exec(`UPDATE balance_accounts SET child = ? WHERE sid = ?`, m, sid)
	return err
}

// kidOf hesabın bağlı olduğu çocuğun adıdır.
func (e *Engine) kidOf(a *account) string {
	if kid := e.accounts[a.profile]; a.profile != "" && kid != nil {
		return kid.name
	}
	return ""
}
