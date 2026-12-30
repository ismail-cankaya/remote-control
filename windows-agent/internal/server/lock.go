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
	remotePolicy.Add(authz.Paired, "lock.get", "lock.set", "lock.cancel", "lock.remove", "lock.permit", "lock.code", "lock.manager")
	localPolicy.Add(authz.Paired, "lock.get", "lock.answer", "lock.ask", "lock.recover").Add(authz.Admin, "lock.remove")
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
	case errors.Is(err, devicelock.ErrSoon):
		return &rpcError{code: protocol.CodeConflict, message: "İzin az önce reddedildi", data: map[string]string{"reason": "too_soon"}}
	case errors.Is(err, devicelock.ErrManager):
		return newErr(protocol.CodeInvalidParams, "Yönetici eklenemiyor ya da son yönetici")
	case errors.Is(err, devicelock.ErrFunctions):
		return newErr(protocol.CodeInvalidParams, "bilinmeyen işlev")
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
			Accounts  []string `json:"accounts"`
			Functions []string `json:"functions"` // yoksa değişmez
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		slices.Sort(p.Accounts)
		slices.Sort(p.Functions)
		want := devicelock.Lock{Manager: client, Name: by.Name, Accounts: slices.Compact(p.Accounts), Functions: slices.Compact(p.Functions)}
		asked, err := l.Ask(want)
		result, detail := audit.ResultAllowed, s.lockNames(want.Accounts)
		if len(want.Functions) > 0 && err == nil {
			detail += " + " + strings.Join(want.Functions, ", ")
		}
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
	case "lock.ask":
		first, err := l.AskPermit()
		if err != nil {
			return nil, lockErr(err)
		}
		if first {
			m.Record(by, msg.Method, audit.ResultAllowed, s.consoleName())
			s.lockAlert(l.Lock(), "ask")
		}
	case "lock.recover":
		if err := s.lockRecover(by, msg); err != nil {
			return nil, err
		}
	case "lock.permit":
		var p struct {
			Allow *bool `json:"allow"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Allow == nil {
			return nil, newErr(protocol.CodeInvalidParams, "allow gerekli")
		}
		detail := "10 dk izin"
		if !*p.Allow {
			detail = "izin yok"
		}
		if err := s.lockDone(by, msg.Method, detail, l.Permit(client, *p.Allow)); err != nil {
			return nil, err
		}
	case "lock.code":
		code, err := l.NewCode(client)
		if err := s.lockDone(by, msg.Method, "", err); err != nil {
			return nil, err
		}
		view := s.lockView(client)
		view["code"] = code
		return view, nil
	case "lock.manager":
		var p struct {
			ID string `json:"id"`
			On *bool  `json:"on"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.On == nil || p.ID == "" {
			return nil, newErr(protocol.CodeInvalidParams, "id ve on gerekli")
		}
		d, ok := s.d.Store.ByID(p.ID)
		if *p.On && (!ok || d.Guest()) {
			return nil, newErr(protocol.CodeInvalidParams, "eşleşmiş cihaz bulunamadı")
		}
		detail := d.Name + " eklendi"
		if !*p.On {
			detail = d.Name + " çıkarıldı"
		}
		if err := s.lockDone(by, msg.Method, detail, l.SetManager(client, devicelock.Manager{ID: p.ID, Name: d.Name}, *p.On)); err != nil {
			return nil, err
		}
	case "lock.remove":
		cur := l.Lock()
		if !by.Local && cur != nil && !cur.Manages(client) {
			m.Record(by, msg.Method, audit.ResultDenied, "")
			return nil, lockErr(devicelock.ErrOther)
		}
		if by.Local && s.permitOnly(by.ID) {
			return nil, errLocked("Kilidi kaldırmak için ebeveyn parolası gerekli")
		}
		if err := l.Remove(); err != nil {
			return nil, lockErr(err)
		}
		if by.Local {
			s.lockAlert(cur, "open")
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

// lockDone sonucu günlüğe yazar.
func (s *ControlServer) lockDone(by authz.Subject, method, detail string, err error) *rpcError {
	if err != nil {
		s.d.Authz.Record(by, method, audit.ResultDenied, detail)
		return lockErr(err)
	}
	s.d.Authz.Record(by, method, audit.ResultAllowed, detail)
	return nil
}

// lockRecover kurtarma koduyla kilidi kaldırır; yanlış kod parola denemesi sayılır.
func (s *ControlServer) lockRecover(by authz.Subject, msg protocol.Message) *rpcError {
	var p struct {
		Code string `json:"code"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return err
	}
	if len(p.Code) > maxPassword {
		return newErr(protocol.CodeInvalidParams, "kod çok uzun")
	}
	l, m := s.d.Lock, s.d.Authz
	cur := l.Lock()
	if cur == nil || cur.Code == nil {
		return lockErr(devicelock.ErrNone)
	}
	if err := m.Try(by.Key(), func() error { return l.CheckCode(p.Code) }); err != nil {
		m.Record(by, msg.Method, audit.ResultDenied, "")
		return elevationErr(err)
	}
	if err := l.Remove(); err != nil {
		return lockErr(err)
	}
	m.Record(by, msg.Method, audit.ResultAllowed, "")
	s.lockAlert(cur, "open")
	return nil
}

// permitOnly: kilit geçerli ve id'nin yetkisi ebeveyn parolasıyla değil izinle açıldı. İzin kilidi
// kaldırmaya ve yönetenin eşleşmesini silmeye yetmez.
func (s *ControlServer) permitOnly(id string) bool {
	_, locked := s.d.Authz.LockedBy(id)
	return locked && !s.d.Authz.ByParent(id)
}

// keepsManager: yetkisi yalnız izinden gelen, kilidi yöneten cihazın eşleşmesini kaldıramaz.
func (s *ControlServer) keepsManager(id string, msg protocol.Message) bool {
	var p struct {
		ClientID string `json:"clientId"`
	}
	if s.d.Lock == nil || decodeParams(msg.Params, &p) != nil {
		return false
	}
	l := s.d.Lock.Lock()
	return l != nil && l.Manages(p.ClientID) && s.permitOnly(id)
}

func (s *ControlServer) lockAlert(l *devicelock.Lock, what string) {
	if l == nil || s.d.ClockAlerts == nil {
		return
	}
	var to []string
	for _, x := range l.Managers() {
		to = append(to, x.ID)
	}
	s.d.ClockAlerts.LockAlert(to, what, s.consoleName())
}

// consoleName ekrandaki hesabın kısa adıdır; bulunamazsa boş.
func (s *ControlServer) consoleName() string { return shortName(s.d.Lock.ConsoleName()) }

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
	functions := []string{}
	if show != nil {
		functions = append(functions, show.Functions...)
		out["manager"], out["mine"] = show.Name, show.Manages(client)
		if _, ok := s.d.Store.ByID(show.Manager); !ok {
			out["managerGone"] = true
		}
	}
	out["known"] = devicelock.Functions
	out["functions"], out["closed"] = functions, append([]string{}, l.Closed()...)
	if cur != nil {
		out["asking"], out["permitSeconds"], out["recovery"] = l.Asking(), seconds(l.Permitted()), cur.Code != nil
		if cur.Manages(client) {
			s.lockManagers(client, cur, out)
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

// lockManagers yönetenleri ve yedek yapılabilecek cihazları ekler; yalnız yöneten görür.
func (s *ControlServer) lockManagers(client string, l *devicelock.Lock, out map[string]any) {
	managers, devices := []map[string]any{}, []map[string]any{}
	for _, x := range l.Managers() {
		managers = append(managers, map[string]any{"id": x.ID, "name": x.Name, "self": x.ID == client})
	}
	for _, d := range s.d.Store.List() {
		if !d.Guest() && !l.Manages(d.ClientID) {
			devices = append(devices, map[string]any{"id": d.ClientID, "name": d.Name})
		}
	}
	out["managers"], out["devices"] = managers, devices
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
