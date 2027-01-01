package server

import (
	"context"
	"encoding/json"
	"errors"
	"math"
	"strconv"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen"
)

// Yönetici Modu (ADR-0063, protocol/README.md §5.18).

const (
	remotePrefix = "c:" // kumandanın kendi seçtiği kimlik yerel bağlantıyla karışmasın
	localPrefix  = "local:"
	localKey     = "local"

	maxPassword = 1024
	maxAccount  = 512
)

// ClientOf öznenin kumanda kimliğidir; yerel bağlantıda boş.
func ClientOf(subject string) string {
	id, ok := strings.CutPrefix(subject, remotePrefix)
	if !ok {
		return ""
	}
	return id
}

var elevationMethods = []string{"elevation.status", "elevation.begin", "elevation.touch", "elevation.end"}

// remotePolicy, kontrol kanalının listesidir; listede olmayan metot çalışmaz.
var remotePolicy = authz.Policy{}.
	Add(authz.Public, "hello", "pairing.claim", "pairing.begin", "pairing.reveal", "pairing.confirm").
	Add(authz.Paired, elevationMethods...).
	Add(authz.Paired,
		"device.info", "device.capabilities",
		"power.shutdown", "power.restart", "power.cancel", "power.state",
		"power.sleep", "power.hibernate", "power.logoff", "power.lock",
		"system.info",
		"process.list", "process.kill", "process.watch",
		"app.list", "app.icons", "app.launch",
		"window.list", "window.activate", "window.close",
		"clipboard.get", "clipboard.set", "clipboard.watch", "clipboard.image", "clipboard.setImage",
		"audio.get", "audio.set", "audio.mute", "audio.mediaKey",
		"media.get", "media.control", "media.art",
		"input.keys", "input.send", "pointer.move", "pointer.hide",
		"fs.roots", "fs.list", "fs.search", "fs.stat", "fs.mkdir", "fs.rename", "fs.delete",
		"screen.monitors", "screen.start", "screen.answer", "screen.configure", "screen.cursor", "screen.elevate", "screen.sendSas", "screen.record", "screen.stop",
		"gamepad.status", "gamepad.start", "gamepad.answer", "gamepad.stop",
		"support.answer", "support.close", "support.end",
	).
	Add(authz.Admin, "support.request", "support.add")

// localPolicy, yerel yönetim kanalının listesidir. Paired: anahtar dosyasını okuyabilen uygulama.
var localPolicy = authz.Policy{}.
	Add(authz.Paired, elevationMethods...).
	Add(authz.Paired, supportLocal...).
	Add(authz.Paired, "admin.pairing.cancel", "admin.pairing.decide", "admin.settings.get", "admin.language.set", "admin.devices.list",
		"admin.power.cancel", "admin.automations.list", "admin.automations.history").
	Add(authz.Admin, "admin.pairing.start", "admin.settings.set", "admin.devices.revoke",
		"admin.automations.save", "admin.automations.remove")

func unknownMethod(m string) *rpcError {
	return newErr(protocol.CodeUnknownMethod, "bilinmeyen metot: "+m)
}

// elevationErr, yetki hatalarını protokole eşler; tanımadığı hatada nil döner.
func elevationErr(err error) *rpcError {
	denied := func(msg, reason string) *rpcError {
		return &rpcError{code: protocol.CodePermissionDenied, message: msg, data: map[string]string{"reason": reason}}
	}
	var bp *authz.BadPasswordError
	var lo *authz.LockedOutError
	switch {
	case errors.As(err, &bp):
		return &rpcError{code: protocol.CodePermissionDenied, message: "Parola yanlış",
			data: map[string]any{"reason": "bad_password", "remainingAttempts": bp.Remaining}}
	case errors.As(err, &lo):
		return &rpcError{code: protocol.CodeUnavailable, message: "Çok fazla hatalı deneme; daha sonra yeniden deneyin",
			data: map[string]any{"reason": "locked_out", "retryAfter": seconds(lo.RetryAfter)}}
	case errors.Is(err, authz.ErrAdminRequired):
		return denied("Yönetici Modu gerekli", "admin_required")
	case errors.Is(err, authz.ErrRejected):
		return denied("PC'de reddedildi", "rejected")
	case errors.Is(err, authz.ErrPromptTimeout):
		return denied("PC'de yanıt verilmedi", "timeout")
	case errors.Is(err, authz.ErrAccountRequired):
		return denied("Windows yönetici hesabının adı ve parolası gerekli", "account_required")
	case errors.Is(err, authz.ErrLocked):
		return denied("Ayarlar kilitli; ebeveyn parolası gerekli", reasonLocked)
	case errors.Is(err, authz.ErrSignature):
		return denied("Onay doğrulanamadı; yeniden deneyin", "bad_signature")
	case errors.Is(err, authz.ErrNotAdmin):
		return denied("Bu hesap Yönetici Modu'nu açamaz", "not_admin")
	case errors.Is(err, authz.ErrBlank):
		return denied("Bu Windows hesabının parolası yok", "blank_password")
	case errors.Is(err, authz.ErrNoSession):
		return unavailableReason("PC'de oturum açık değil", "no_session")
	case errors.Is(err, authz.ErrPasswordRequired):
		return newErr(protocol.CodeInvalidParams, "password gerekli")
	case errors.Is(err, authz.ErrBusy):
		return unavailableReason("Onay isteği zaten sürüyor", "busy")
	case errors.Is(err, authz.ErrDisconnected):
		return errUnavailable("Bağlantı kapandı")
	case errors.Is(err, authz.ErrAuditUnavailable):
		return unavailableReason("Denetim günlüğü yazılamadığı için işlem yapılmadı", "audit_unavailable")
	}
	return nil
}

func seconds(d time.Duration) int { return int(math.Ceil(d.Seconds())) }

// elevationStatus id'nin durumudur; id Subject.ID'dir.
func elevationStatus(m *authz.Manager, id string, st authz.Status) map[string]any {
	res := map[string]any{"active": st.Active, "method": m.Method(), "strict": m.Strict()}
	if m.AccountRequired() {
		res["accountRequired"] = true
		if m.ParentAccepted() {
			res["parentPassword"] = true
		}
		if !st.Active {
			n := m.Notice()
			res["user"], res["userLimited"] = n.User, n.UserLimited
			res["limitedAccounts"], res["adminAccounts"] = n.Limited, n.Admins
		}
	}
	if by, locked := m.LockedBy(id); locked { // eski uygulama da ebeveyn parolasını sorsun
		res["accountRequired"], res["parentPassword"], res["lockedBy"] = true, true, by
		if m.Permitted(id) {
			res["permit"] = true
		}
	}
	if ClientOf(id) != "" && m.SupportsKey() {
		res["key"] = m.KeyUsable(id)
	}
	if st.Active {
		res["idleSeconds"], res["remainingSeconds"] = seconds(st.Idle), seconds(st.Remaining)
	}
	return res
}

// elevation, `elevation.*` isteklerini iki kanal için işler.
func elevation(ctx context.Context, m *authz.Manager, s authz.Subject, method string, raw json.RawMessage) (any, *rpcError) {
	if m == nil {
		return nil, unavailableReason("Yönetici Modu bu cihazda yok", "unsupported")
	}
	switch method {
	case "elevation.status":
		return elevationStatus(m, s.ID, m.Status(s.ID)), nil
	case "elevation.touch":
		return elevationStatus(m, s.ID, m.Touch(s.ID)), nil
	case "elevation.end":
		m.End(s.ID)
		return elevationStatus(m, s.ID, authz.Status{}), nil
	case "elevation.begin":
		var p struct {
			Account     string  `json:"account"`
			Password    *string `json:"password"`
			IdleMinutes int     `json:"idleMinutes"`
		}
		if err := decodeParams(raw, &p); err != nil {
			return nil, err
		}
		if p.Password != nil && len(*p.Password) > maxPassword {
			return nil, newErr(protocol.CodeInvalidParams, "password çok uzun")
		}
		if len(p.Account) > maxAccount {
			return nil, newErr(protocol.CodeInvalidParams, "account çok uzun")
		}
		if p.IdleMinutes < 0 || p.IdleMinutes > 60 {
			return nil, newErr(protocol.CodeInvalidParams, "idleMinutes 1-60 arasında olmalı")
		}
		st, err := m.BeginAs(ctx, s, strings.TrimSpace(p.Account), p.Password, time.Duration(p.IdleMinutes)*time.Minute)
		if err != nil {
			if e := elevationErr(err); e != nil {
				return nil, e
			}
			return nil, newErr(protocol.CodeInternal, "Yönetici Modu açılamadı")
		}
		return elevationStatus(m, s.ID, st), nil
	}
	return nil, unknownMethod(method)
}

// guard, yönetici isteyen işi yetki ve günlükten geçirip çalıştırır.
func guard(ctx context.Context, m *authz.Manager, s authz.Subject, msg protocol.Message, detail string, run func() (any, *rpcError)) (any, *rpcError) {
	if m == nil {
		return nil, elevationErr(authz.ErrAdminRequired)
	}
	method := msg.Method
	var err error
	if auditNextPage(msg) || quietReads[method] {
		err = m.RequireQuiet(ctx, s, method)
	} else {
		err = m.RequireDetail(ctx, s, method, detail)
	}
	if err != nil {
		return nil, elevationErr(err)
	}
	res, rerr := run()
	if rerr != nil {
		m.Failed(s, method, rerr.code)
	}
	return res, rerr
}

// auditDetail izin verilen satıra yazılacak ayrıntıdır.
func (s *ControlServer) auditDetail(msg protocol.Message) string {
	if d := settingsDetail(msg); d != "" {
		return d
	}
	return s.balanceDetail(msg)
}

func (c *conn) subject() authz.Subject {
	c.mu.Lock()
	id := c.clientID
	c.mu.Unlock()
	return authz.Subject{ID: remotePrefix + id, Name: c.requesterName()}
}

// Elevate, Elevated ve Touch, conn'u yayın sahibi (screen.Owner) yapar.
func (c *conn) Elevate(ctx context.Context, password *string) error {
	m := c.s.d.Authz
	if m == nil {
		return authz.ErrAuditUnavailable
	}
	s := c.subject()
	if m.Touch(s.ID).Active {
		return nil
	}
	_, err := m.Begin(ctx, s, password, 0)
	return err
}

func (c *conn) Elevated() bool { return c.s.d.Authz != nil && c.s.d.Authz.Active(c.subject().ID) }

func (c *conn) Touch() {
	if m := c.s.d.Authz; m != nil {
		c.mu.Lock()
		id := c.clientID
		c.mu.Unlock()
		m.Touch(remotePrefix + id)
	}
}

// prompting: bilgisayarda onay sorusu açık; uzaktan tuş ve tıklama iletilmez.
func (s *ControlServer) prompting() bool {
	return s.d.Authz != nil && s.d.Authz.Prompting() || s.d.Support != nil && s.d.Support.Prompting()
}

// elevationChanged, yetki açılınca ya da kapanınca yayını uydurur ve sahibine bildirir.
func (s *ControlServer) elevationChanged(id string, st authz.Status, reason string) {
	data := elevationStatus(s.d.Authz, id, st)
	data["reason"] = reason
	if clientID, ok := strings.CutPrefix(id, remotePrefix); ok {
		if !st.Active {
			s.enforceStrict(clientID)
		}
		if s.d.Screen != nil {
			if err := s.d.Screen.SyncElevation(context.Background()); err != nil {
				s.d.Log.Warn("yönetici kontrolü yayına uygulanamadı", "err", err)
			}
		}
		s.reg.each(func(c *conn) {
			c.mu.Lock()
			mine := c.clientID == clientID
			c.mu.Unlock()
			if mine {
				c.sendEvent("elevation.changed", data)
			}
		})
		return
	}
	if f := s.localElevation; f != nil {
		f(id, data)
	}
}

// localConn, yerel kanalın bir bağlantısıdır; yetkisi onunla biter.
type localConn struct {
	*wire
	subject authz.Subject
	guard   guardProof
}

func (a *AdminServer) newLocalConn(w *wire) *localConn {
	n := a.next.Add(1)
	return &localConn{wire: w, subject: authz.Subject{
		ID: localPrefix + strconv.FormatInt(n, 10), Name: "Bu bilgisayar", LockKey: localKey, Local: true}}
}

func (a *AdminServer) elevationChanged(id string, data map[string]any) {
	for _, c := range a.targets() {
		if c.subject.ID == id {
			c.sendEvent("elevation.changed", data)
		}
	}
}

var _ screen.Owner = (*conn)(nil)
