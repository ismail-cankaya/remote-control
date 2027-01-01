package server

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/support"
)

// Sıkı mod (ADR-0065): açıkken uzaktan yapılan her işlem Yönetici Modu ister.

const reasonAdminRequired = "admin_required"

func methodSet(ms ...string) map[string]bool {
	set := map[string]bool{}
	for _, m := range ms {
		set[m] = true
	}
	return set
}

var (
	// strictFree sıkı modda da serbesttir: durum okuma, Yönetici Modu ve yayını bitirme.
	// Listede olmayan yeni metot kendiliğinden yetki ister.
	strictFree = methodSet(append([]string{
		"device.info", "device.capabilities", "system.info", "power.state", "gamepad.status", "admin.settings.get",
		"balance.password",                    // kanıtını kendi taşır: bugünkü parola ya da Windows yöneticisi
		"balance.shutdownLock",                // aynı
		"balance.quick", "balance.quickNonce", // her işlem parola ya da imza ister

		"screen.stop", "gamepad.stop", "support.close", "support.end"}, elevationMethods...)...)

	// strictLogged sıkı modda denetim günlüğüne yazılır; saniyede çok kez gelen istekler yazılmaz.
	strictLogged = methodSet(
		"power.shutdown", "power.restart", "power.cancel", "power.sleep", "power.hibernate", "power.logoff", "power.lock",
		"process.kill", "app.launch", "window.close", "clipboard.get", "clipboard.set", "clipboard.image", "clipboard.setImage",
		"fs.mkdir", "fs.rename", "fs.delete", "screen.start", "gamepad.start", "message.send", "support.request", "support.add")
)

func (s *ControlServer) strict() bool { return s.d.Authz != nil && s.d.Authz.Strict() }

// strictDenied: sıkı mod açık ve kumandanın Yönetici Modu kapalı.
func (s *ControlServer) strictDenied(clientID string) bool {
	return s.strict() && !s.d.Authz.Active(remotePrefix+clientID)
}

func (c *conn) strictBlocked() bool { return c.s.strictDenied(c.ClientID()) }

// strictGuard, Yönetici Modu istemeyen metotları sıkı modda yetkiden geçirir.
func (c *conn) strictGuard(msg protocol.Message, run func() (any, *rpcError)) (any, *rpcError) {
	if !c.s.strict() || strictFree[msg.Method] {
		return run()
	}
	m, s, logged := c.s.d.Authz, c.subject(), strictLogged[msg.Method]
	if logged {
		if err := m.Require(c.ctx, s, msg.Method); err != nil {
			return nil, elevationErr(err)
		}
	} else if !m.Active(s.ID) {
		return nil, elevationErr(authz.ErrAdminRequired)
	}
	res, err := run()
	if err != nil && logged {
		m.Failed(s, msg.Method, err.code)
	}
	if (msg.Method == "screen.start" || msg.Method == "gamepad.start") && c.strictBlocked() {
		c.s.endLive(c.ClientID()) // başlarken süre doldu
	}
	return res, err
}

// enforceStrict sıkı modda yetkisi olmayan kumandanın süren işlerini bitirir.
func (s *ControlServer) enforceStrict(clientID string) {
	if s.strictDenied(clientID) {
		s.endLive(clientID)
	}
}

// enforceStrictAll sıkı mod açılınca çağrılır.
func (s *ControlServer) enforceStrictAll() {
	ids := map[string]bool{}
	s.reg.each(func(c *conn) { ids[c.ClientID()] = true })
	for _, id := range s.transfers.clients() {
		ids[id] = true
	}
	for id := range ids {
		s.enforceStrict(id)
	}
}

// endLive kumandanın yayınını, kolunu, basılı tuşlarını ve dosya/ses aktarımlarını bitirir.
func (s *ControlServer) endLive(clientID string) {
	s.transfers.cancel(clientID)
	if s.d.Gamepad != nil {
		s.d.Gamepad.RevokeClient(clientID, reasonAdminRequired)
	}
	s.reg.each(func(c *conn) {
		if c.ClientID() != clientID {
			return
		}
		if s.d.Screen != nil {
			s.d.Screen.Revoke(c, reasonAdminRequired)
		}
		if s.d.Support != nil {
			s.d.Support.Revoke(c, support.ReasonAdminRequired)
		}
		go c.releaseInput()
	})
}

// announceStrict her kumandaya sıkı modun yeni durumunu bildirir.
func (s *ControlServer) announceStrict() {
	if s.d.Authz == nil {
		return
	}
	s.reg.each(func(c *conn) {
		id := remotePrefix + c.ClientID()
		data := elevationStatus(s.d.Authz, id, s.d.Authz.Status(id))
		data["reason"] = "strict"
		c.sendEvent("elevation.changed", data)
	})
}

// transferSet süren /files ve /audio istekleridir.
type transferSet struct {
	mu  sync.Mutex
	all map[*httpTransfer]struct{}
}

type httpTransfer struct {
	client string
	stop   func()
}

func (t *transferSet) add(tr *httpTransfer) (remove func()) {
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.all == nil {
		t.all = map[*httpTransfer]struct{}{}
	}
	t.all[tr] = struct{}{}
	return func() {
		t.mu.Lock()
		defer t.mu.Unlock()
		delete(t.all, tr)
	}
}

func (t *transferSet) clients() (ids []string) {
	t.mu.Lock()
	defer t.mu.Unlock()
	for tr := range t.all {
		ids = append(ids, tr.client)
	}
	return ids
}

func (t *transferSet) cancel(client string) {
	t.mu.Lock()
	defer t.mu.Unlock()
	for tr := range t.all {
		if tr.client == client {
			tr.stop()
		}
	}
}

// strictHTTP /files ve /audio isteklerini sıkı modda yetkiden geçirir; sürerken yetki biterse keser.
func (s *ControlServer) strictHTTP(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		tok, _ := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
		if tok == "" {
			next.ServeHTTP(w, r) // 401'i yolun kendisi verir
			return
		}
		d, ok := s.d.Store.FindByToken(tok)
		if !ok {
			next.ServeHTTP(w, r)
			return
		}
		ctx, cancel := context.WithCancel(r.Context())
		defer cancel()
		rc := http.NewResponseController(w)
		remove := s.transfers.add(&httpTransfer{client: d.ClientID, stop: func() {
			cancel()
			_ = rc.SetReadDeadline(time.Now()) // bekleyen okuma ve yazma da çözülsün
			_ = rc.SetWriteDeadline(time.Now())
		}})
		defer remove()
		if s.strictDenied(d.ClientID) { // kayıttan sonra bakılır: arada biten yetki kaçmaz
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(http.StatusForbidden)
			_ = json.NewEncoder(w).Encode(map[string]any{"code": protocol.CodePermissionDenied,
				"message": "Yönetici Modu gerekli", "data": map[string]string{"reason": reasonAdminRequired}})
			return
		}
		r = r.WithContext(ctx)
		r.Body = &ctxBody{ReadCloser: r.Body, ctx: ctx}
		next.ServeHTTP(&ctxWriter{ResponseWriter: w, ctx: ctx}, r)
	})
}

type ctxBody struct {
	io.ReadCloser
	ctx context.Context
}

func (b *ctxBody) Read(p []byte) (int, error) {
	if err := b.ctx.Err(); err != nil {
		return 0, err
	}
	return b.ReadCloser.Read(p)
}

type ctxWriter struct {
	http.ResponseWriter
	ctx context.Context
}

func (w *ctxWriter) Write(p []byte) (int, error) {
	if err := w.ctx.Err(); err != nil {
		return 0, err
	}
	return w.ResponseWriter.Write(p)
}

// Unwrap, http.ResponseController'ın alttaki yazıcıya ulaşmasını sağlar.
func (w *ctxWriter) Unwrap() http.ResponseWriter { return w.ResponseWriter }
