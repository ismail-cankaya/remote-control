package server

import (
	"errors"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/devicelock"
	"remotecontrol/windows-agent/internal/protocol"
)

// Ayar kilidi (7.4.0, ADR-0105, protocol/README.md §5.25). Kumanda ister, bilgisayarda ebeveyn
// parolasıyla onaylanır. Ayarları kapatan authz'dir: kilit geçerliyken Yönetici Modu'nu yöneticiden
// başkası için yalnız ebeveyn parolası açar.

const (
	eventLock    = "lock.changed"
	reasonLocked = "locked"
)

func init() {
	remotePolicy.Add(authz.Paired, "lock.get", "lock.set", "lock.cancel", "lock.remove")
	localPolicy.Add(authz.Paired, "lock.get", "lock.answer").Add(authz.Admin, "lock.remove")
	strictFree["lock.get"] = true
}

func errLocked(msg string) *rpcError {
	return &rpcError{code: protocol.CodePermissionDenied, message: msg, data: map[string]string{"reason": reasonLocked}}
}

func lockErr(err error) *rpcError {
	switch {
	case errors.Is(err, devicelock.ErrOther):
		return errLocked("Kilidi başka bir cihaz yönetiyor")
	case errors.Is(err, devicelock.ErrNone):
		return newErr(protocol.CodeInvalidParams, "Bekleyen istek ya da kilit yok")
	case errors.Is(err, devicelock.ErrAccounts):
		return newErr(protocol.CodeInvalidParams, "accounts kilitlenebilen hesaplardan olmalı")
	}
	return newErr(protocol.CodeInternal, "Kilit kaydedilemedi")
}

// lockable: kilit bu bilgisayarda kurulabilir.
func (s *ControlServer) lockable() bool {
	return s.d.Lock != nil && s.d.Parent != nil && s.d.Authz != nil && s.d.Authz.Audit() != nil
}

// lock `lock.*` isteklerini iki kanal için işler; client yerel kanalda boştur.
func (s *ControlServer) lock(by authz.Subject, client string, msg protocol.Message) (any, *rpcError) {
	if !s.lockable() {
		return nil, unavailableReason("Kilit bu bilgisayarda kullanılamıyor", "unsupported")
	}
	l, m := s.d.Lock, s.d.Authz
	switch msg.Method {
	case "lock.get":
	case "lock.set":
		var p struct {
			Accounts []string `json:"accounts"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		slices.Sort(p.Accounts)
		want := devicelock.Lock{Manager: client, Name: by.Name, Accounts: slices.Compact(p.Accounts)}
		asked, err := l.Ask(want)
		result, detail := audit.ResultAllowed, s.lockNames(want.Accounts)
		if err != nil {
			result = audit.ResultDenied
		} else if asked {
			detail += ", onay istendi"
		}
		m.Record(by, msg.Method, result, detail)
		if err != nil {
			return nil, lockErr(err)
		}
	case "lock.cancel":
		l.Cancel(client)
	case "lock.answer":
		if err := s.lockAnswer(by, msg); err != nil {
			return nil, err
		}
	case "lock.remove":
		if cur := l.Lock(); !by.Local && cur != nil && cur.Manager != client {
			m.Record(by, msg.Method, audit.ResultDenied, "")
			return nil, lockErr(devicelock.ErrOther)
		}
		if err := l.Remove(); err != nil {
			return nil, lockErr(err)
		}
		if !by.Local { // yerel kanalda satırı yetki kapısı yazdı
			m.Record(by, msg.Method, audit.ResultAllowed, "")
		}
	default:
		return nil, unknownMethod(msg.Method)
	}
	return s.lockView(client), nil
}

// lockAnswer bilgisayardaki yanıttır. Onay ebeveyn parolası ister: yoksa ekranın başındaki herkes
// ebeveyni dışarıda bırakabilirdi.
func (s *ControlServer) lockAnswer(by authz.Subject, msg protocol.Message) *rpcError {
	var p struct {
		Approve  *bool  `json:"approve"`
		Password string `json:"password"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return err
	}
	if p.Approve == nil || len(p.Password) > maxPassword {
		return newErr(protocol.CodeInvalidParams, "approve gerekli")
	}
	l, m := s.d.Lock, s.d.Authz
	req, _ := l.Request()
	if req == nil {
		return lockErr(devicelock.ErrNone)
	}
	who := authz.Subject{ID: by.ID, Name: by.Name, LockKey: by.LockKey}
	if !*p.Approve {
		l.Deny()
		m.Record(who, msg.Method, audit.ResultDenied, req.Name)
		return nil
	}
	if !s.d.Parent.Set() {
		return unavailableReason("Önce ebeveyn parolası koyun", "parent_password")
	}
	if err := s.d.Parent.Prove(by.Key(), "", p.Password); err != nil {
		m.Record(who, msg.Method, audit.ResultDenied, req.Name)
		return s.parentErr(msg.Method, err)
	}
	if _, ok := s.d.Store.ByID(req.Manager); !ok {
		l.Deny()
		return lockErr(devicelock.ErrNone)
	}
	if err := l.Approve(req.Manager); err != nil {
		return lockErr(err)
	}
	s.d.Pairing.Cancel() // kilitten önce açılmış eşleştirme kodu geçersiz
	m.Record(who, msg.Method, audit.ResultAllowed, req.Name+": "+s.lockNames(req.Accounts))
	return nil
}

func (s *ControlServer) lockNames(sids []string) string {
	list, _ := s.d.Lock.Lockable()
	var names []string
	for _, a := range list {
		if slices.Contains(sids, a.SID) {
			names = append(names, shortName(a.Name))
		}
	}
	return strings.Join(names, ", ")
}

// lockView kilidin durumudur. state: off, pending ya da on.
func (s *ControlServer) lockView(client string) map[string]any {
	l := s.d.Lock
	cur := l.Lock()
	req, until := l.Request()
	out := map[string]any{"state": "off", "parentPassword": s.d.Parent.Set(), "effective": l.Effective()}
	show := cur
	if req != nil {
		show = req
		out["state"], out["until"] = "pending", until.UTC().Format(time.RFC3339)
	} else if cur != nil {
		out["state"] = "on"
	}
	if show != nil {
		out["manager"], out["mine"] = show.Name, client != "" && show.Manager == client
		if _, ok := s.d.Store.ByID(show.Manager); !ok {
			out["managerGone"] = true
		}
	}
	accounts := []map[string]any{}
	list, err := l.Lockable()
	if err != nil {
		s.d.Log.Warn("hesaplar okunamadı", "err", err)
	}
	for _, a := range list {
		x := map[string]any{"sid": a.SID, "name": shortName(a.Name), "locked": show != nil && slices.Contains(show.Accounts, a.SID)}
		if l.Own(a.SID) {
			x["own"], x["admin"] = true, a.Admin
		}
		accounts = append(accounts, x)
	}
	out["accounts"] = accounts
	return out
}

// LockChanged kilit ya da ekrandaki hesap değişince çağrılır: ebeveyn parolasıyla açılmamış yetkiler
// kapanır, iki kanala haber gider.
func (s *ControlServer) LockChanged() {
	if !s.lockable() {
		return
	}
	s.d.Authz.EndLocked()
	s.reg.each(func(c *conn) { go c.sendEvent(eventLock, struct{}{}) })
	if s.localEvent != nil {
		s.localEvent(eventLock, struct{}{})
	}
}
