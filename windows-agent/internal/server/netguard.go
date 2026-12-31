package server

import (
	"context"
	"crypto/ecdsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/netguard"
	"remotecontrol/windows-agent/internal/protocol"
)

// Güvenlik ağı köprüsü (5.7.1, ADR-0085, protocol/README.md §5.24). Kuralları motor saklar ve
// uygular; burada yalnız kimlik, parola denetimi ve denetim günlüğü vardır.

const (
	eventNetguard = "netguard.changed"
	// guardIdle: sayfa bu kadar kullanılmazsa parola ya da parmak izi yeniden istenir.
	guardIdle = 10 * time.Minute
)

// guardForward motora olduğu gibi iletilenlerdir; hepsi kanıt ister. true: günlüğe yazılır.
var guardForward = map[string]bool{
	"netguard.rules.get": false, "netguard.rules.put": true,
	"netguard.check":   false,
	"netguard.log.get": false, "netguard.log.clear": true,
	"netguard.managers.get": false, "netguard.managers.set": true, "netguard.managers.remove": true,
}

func init() {
	own := []string{"netguard.status", "netguard.unlock", "netguard.lock"}
	remotePolicy.Add(authz.Paired, own...).Add(authz.Paired, "netguard.nonce", "netguard.key")
	for m := range guardForward {
		remotePolicy.Add(authz.Paired, m)
		strictFree[m] = true // kanıtını kendi taşır
	}
	for _, m := range append([]string{"netguard.nonce", "netguard.key"}, own...) {
		strictFree[m] = true
	}
	// Cihazın başındaki kuralları göremez; yalnız yöneticiyi seçer.
	localPolicy.Add(authz.Paired, own...).
		Add(authz.Paired, "netguard.managers.get", "netguard.managers.set", "netguard.managers.remove")
}

// NetguardService motorun köprüsüdür (netguard.Bridge).
type NetguardService interface {
	Info() netguard.Info
	IsManager(id string) bool
	Refresh()
	Call(ctx context.Context, method string, from netguard.From, params any) (json.RawMessage, error)
}

// guardProof bir bağlantının doğrulanmış kanıtıdır; bağlantıyla birlikte biter.
type guardProof struct {
	mu    sync.Mutex
	until time.Time
	grant authz.Grant // parolası ya da anahtarı
}

// ok kanıt geçerliyse süresini uzatır.
func (g *guardProof) ok(now time.Time) bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	if !now.Before(g.until) {
		return false
	}
	g.until = now.Add(guardIdle)
	return true
}

func (g *guardProof) set(until time.Time, by authz.Grant) {
	g.mu.Lock()
	g.until, g.grant = until, by
	g.mu.Unlock()
}

// by kanıtın parolasıdır; parmak iziyle açılmışsa boştur, anahtar yeni bir anahtarı tanıtamaz.
func (g *guardProof) by() authz.Grant { g.mu.Lock(); defer g.mu.Unlock(); return g.grant }

type unlockParams struct {
	Account   string `json:"account"`
	Password  string `json:"password"`
	Signature string `json:"signature"`
}

// unlockText telefonun imzaladığı metindir.
func unlockText(device, nonce string) string { return "rc-netguard-unlock\n" + device + "\n" + nonce }

// verifyQuick parola yerine geçen imzayı doğrular; anahtarı o parola tanıtmış olmalıdır (ADR-0114).
func (s *ControlServer) verifyQuick(client, text, signature string) error {
	if !s.d.Parent.KeyProves(client) {
		return errQuickProof
	}
	return s.verifyKey(client, text, signature)
}

// verifyKey imzayı kumandanın kayıtlı onay anahtarıyla doğrular.
func (s *ControlServer) verifyKey(client, text, signature string) error {
	der, err := s.d.Parent.QuickKey(client)
	if err != nil {
		return err
	}
	sig, err := base64.StdEncoding.DecodeString(signature)
	if err != nil || der == nil {
		return errQuickProof
	}
	key, err := quickKeyOf(der)
	if err != nil {
		return errQuickProof
	}
	h := sha256.Sum256([]byte(text))
	if !ecdsa.VerifyASN1(key, h[:], sig) {
		return errQuickProof
	}
	return nil
}

// netguard `netguard.*` isteklerini iki kanal için işler; by.Local cihazın başıdır.
func (s *ControlServer) netguard(ctx context.Context, by authz.Subject, client string, g *guardProof, msg protocol.Message) (any, *rpcError) {
	if s.d.Netguard == nil {
		if msg.Method == "netguard.status" {
			return map[string]any{"state": netguard.StateAbsent}, nil
		}
		return nil, guardErr(netguard.ErrNoEngine)
	}
	switch msg.Method {
	case "netguard.status":
		return s.guardStatus(ctx, by, client, g), nil
	case "netguard.lock":
		g.set(time.Time{}, authz.Grant{})
		return map[string]any{}, nil
	case "netguard.nonce":
		return map[string]any{"nonce": s.guardNonces.issue(client, time.Now())}, nil
	case "netguard.unlock":
		if err := s.guardUnlock(by, client, g, msg); err != nil {
			return nil, err
		}
		return s.guardStatus(ctx, by, client, g), nil
	case "netguard.key": // bundan sonra parola yerine parmak izi
		if !g.ok(time.Now()) {
			return nil, errGuardProof()
		}
		if s.d.Parent == nil {
			return nil, elevationErr(authz.ErrAuditUnavailable)
		}
		if err := s.setQuickKey(by, msg, g.by()); err != nil {
			return nil, err
		}
		return s.guardStatus(ctx, by, client, g), nil
	}
	logged, ok := guardForward[msg.Method]
	if !ok {
		return nil, unknownMethod(msg.Method)
	}
	if !g.ok(time.Now()) {
		return nil, errGuardProof()
	}
	params, detail, perr := s.guardParams(msg)
	if perr != nil {
		return nil, perr
	}
	m := s.d.Authz
	if logged {
		if m == nil || m.Audit() == nil {
			return nil, elevationErr(authz.ErrAuditUnavailable)
		}
		if !by.Local && !s.d.Netguard.IsManager(client) {
			m.Record(by, msg.Method, audit.ResultDenied, detail)
			return nil, guardErr(&netguard.Error{Code: "forbidden"})
		}
		m.Record(by, msg.Method, audit.ResultAllowed, detail)
	}
	res, err := s.d.Netguard.Call(ctx, msg.Method, s.guardFrom(by, client, true), params)
	if err != nil {
		e := guardErr(err)
		if logged {
			m.Failed(by, msg.Method, e.code)
		}
		return nil, e
	}
	return res, nil
}

func (s *ControlServer) guardFrom(by authz.Subject, client string, proof bool) netguard.From {
	if by.Local {
		return netguard.From{Local: true, Proof: proof}
	}
	return netguard.From{ID: client, Name: by.Name, Proof: proof}
}

// guardStatus köprünün ve motorun durumudur. Yönetici olmayana motor kurallardan söz etmez.
func (s *ControlServer) guardStatus(ctx context.Context, by authz.Subject, client string, g *guardProof) map[string]any {
	i := s.d.Netguard.Info()
	out := map[string]any{"state": i.State}
	if i.Update != "" {
		out["update"] = i.Update
	}
	if i.Engine != "" {
		out["engine"] = i.Engine
	}
	g.mu.Lock()
	out["unlocked"] = time.Now().Before(g.until)
	g.mu.Unlock()
	auth := map[string]any{"parentPassword": false, "key": false}
	if b := s.d.Parent; b != nil {
		auth["parentPassword"] = b.Set()
		if !by.Local {
			auth["key"] = b.KeyProves(by.ID)
		}
	}
	out["auth"] = auth
	if i.State != netguard.StateReady {
		// Motor çalışmazken de yönetici sayfayı görsün ve nedenini öğrensin.
		out["manager"] = !by.Local && s.d.Netguard.IsManager(client)
		return out
	}
	raw, err := s.d.Netguard.Call(ctx, "netguard.status", s.guardFrom(by, client, false), nil)
	if err != nil {
		out["state"] = netguard.StateStopped
		return out
	}
	out["status"] = raw
	return out
}

// guardUnlock parolayı ya da telefonun imzasını doğrular. Her deneme günlüğe yazılır; beş yanlıştan
// sonra beklemeyi authz uygular.
func (s *ControlServer) guardUnlock(by authz.Subject, client string, g *guardProof, msg protocol.Message) *rpcError {
	var p unlockParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return err
	}
	if len(p.Password) > maxPassword || len(p.Account) > maxAccount || len(p.Signature) > 200 {
		return newErr(protocol.CodeInvalidParams, "kanıt çok uzun")
	}
	m := s.d.Authz
	if m == nil || m.Audit() == nil || s.d.Parent == nil {
		return elevationErr(authz.ErrAuditUnavailable)
	}
	var err error
	var grant authz.Grant
	if p.Signature != "" && !by.Local {
		if nonce := s.guardNonces.take(client, time.Now()); nonce == "" {
			err = errQuickProof
		} else {
			err = s.verifyQuick(by.ID, unlockText(s.d.ID.DeviceID, nonce), p.Signature)
		}
	} else {
		grant, err = s.d.Parent.ProveGrant(by.Key(), strings.TrimSpace(p.Account), p.Password)
	}
	if err != nil {
		m.Record(by, msg.Method, audit.ResultDenied, "")
		if e := quickErr(err); e != nil {
			return e
		}
		return s.parentErr(msg.Method, err)
	}
	m.Record(by, msg.Method, audit.ResultAllowed, "")
	g.set(time.Now().Add(guardIdle), grant)
	return nil
}

// guardParams motora gidecek içeriği ve günlük satırını hazırlar. Günlüğü yönetici olmayan da
// okuyabildiği için site adı yazılmaz.
func (s *ControlServer) guardParams(msg protocol.Message) (params any, detail string, _ *rpcError) {
	switch msg.Method {
	case "netguard.managers.set": // yalnız eşleşmiş cihaz; adı isteyenden alınmaz
		var p struct {
			ID   string `json:"id"`
			Role string `json:"role"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, "", err
		}
		if len(p.Role) > 20 {
			return nil, "", newErr(protocol.CodeInvalidParams, "role")
		}
		for _, d := range s.d.Store.List() {
			if d.ClientID == p.ID {
				to := map[string]string{"id": d.ClientID, "name": d.Name}
				if p.Role != "" { // motorun bildiği görev, ör. yedek yönetici
					to["role"], detail = p.Role, " ("+p.Role+")"
				}
				return to, d.Name + detail, nil
			}
		}
		return nil, "", newErr(protocol.CodeInvalidParams, "cihaz eşleşmemiş")
	case "netguard.managers.remove":
		var p struct {
			ID string `json:"id"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, "", err
		}
		for _, d := range s.d.Store.List() {
			if d.ClientID == p.ID {
				detail = d.Name
			}
		}
	case "netguard.rules.put":
		var p struct {
			List struct {
				Seq   int64             `json:"seq"`
				Mode  string            `json:"mode"`
				Sites []json.RawMessage `json:"sites"`
			} `json:"list"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, "", err
		}
		detail = fmt.Sprintf("%d. liste, %s, %d site", p.List.Seq, guardMode(p.List.Mode), len(p.List.Sites))
	}
	if len(msg.Params) == 0 {
		return nil, detail, nil
	}
	return msg.Params, detail, nil
}

func guardMode(m string) string {
	switch m {
	case "free":
		return "serbest"
	case "list":
		return "yasaklılar kapalı"
	case "allowlist":
		return "yalnız izinliler"
	case "closed":
		return "siteler kapalı"
	}
	return "bilinmeyen kip"
}

func errGuardProof() *rpcError {
	return &rpcError{code: protocol.CodePermissionDenied, message: "Parola ya da parmak izi gerekli", data: map[string]string{"reason": "proof_required"}}
}

// guardErr motorun hatasını protokole çevirir.
func guardErr(err error) *rpcError {
	var e *netguard.Error
	switch {
	case errors.Is(err, netguard.ErrUpdate):
		return unavailableReason("Güvenlik ağı ile uygulamanın sürümleri uyuşmuyor", "update_required")
	case !errors.As(err, &e):
		return unavailableReason("Güvenlik ağı bu cihazda çalışmıyor", "guard_stopped")
	}
	switch e.Code {
	case "forbidden":
		return &rpcError{code: protocol.CodePermissionDenied, message: "Bu cihaz Güvenlik ağının yöneticisi değil", data: map[string]string{"reason": "not_manager"}}
	case "proof_required":
		return errGuardProof()
	case "stale":
		return &rpcError{code: protocol.CodeConflict, message: "Cihazda daha yeni kurallar var", data: map[string]any{"reason": "stale", "seq": e.Data["seq"]}}
	case "update_required":
		return unavailableReason("Bu kural Güvenlik ağının yeni sürümünü istiyor", "update_required")
	case "invalid":
		return newErr(protocol.CodeInvalidParams, e.Message)
	case "unknown_method":
		return unavailableReason("Bu özellik Güvenlik ağının yeni sürümünü istiyor", "update_required")
	}
	return newErr(protocol.CodeInternal, "Güvenlik ağı isteği yapamadı")
}

// NetguardChanged değişikliği yalnız to'daki kumandalara ve cihazın başındaki uygulamaya duyurur.
// Olay içerik taşımaz.
func (s *ControlServer) NetguardChanged(to []string) {
	s.capabilitiesDirty()
	ids := methodSet(to...)
	s.reg.each(func(c *conn) {
		if ids[c.ClientID()] {
			go c.sendEvent(eventNetguard, struct{}{})
		}
	})
	if s.localEvent != nil {
		s.localEvent(eventNetguard, struct{}{})
	}
}

// guardRefresh eşleşme ya da ekrandaki kişi değişince köprüye haber verir.
func (s *ControlServer) guardRefresh() {
	if s.d.Netguard != nil {
		s.d.Netguard.Refresh()
	}
}

// NetguardPeople dijital dengedeki hesaplar ve çocuklardır (netguard.Options.People).
func NetguardPeople(b BalanceService) func() netguard.People {
	return func() (out netguard.People) {
		for _, a := range b.Accounts() {
			id, name := "account:"+a.SID, shortName(a.Name)
			if a.Kid {
				id, name = "kid:"+a.SID, a.Name
			}
			out.List = append(out.List, netguard.Person{ID: id, Name: name, Kid: a.Kid})
			if a.Current {
				out.Current = append(out.Current, id)
			}
		}
		return out
	}
}
