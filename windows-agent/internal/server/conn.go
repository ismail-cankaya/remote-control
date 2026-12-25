package server

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"sync"
	"sync/atomic"
	"time"
	"unicode/utf8"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

// conn, tek bir kumanda bağlantısının durumudur.
type conn struct {
	*wire
	s *ControlServer

	mu         sync.Mutex
	helloDone  bool
	clientID   string      // eşleşmişse
	guestTimer *time.Timer // misafirse süresini bitirir (guest.go)
	flow       *pairing.Flow
	confirming bool
	clipWatch  bool   // `clipboard.changed` istedi
	inputUsed  bool   // `input.send` kullandı
	remote     string // kumandanın adresi
	bluetooth  bool   // Bluetooth'tan geldi (kuruluşta yazılır, değişmez)

	searchCancel context.CancelFunc // süren fs.search (mu ile)

	guard guardProof // Güvenlik ağı sayfasının kanıtı

	pcSem chan struct{} // eşzamanlı Faz 2 isteklerini sınırlar

	revoked atomic.Bool        // eşleştirmesi kaldırıldı: hiçbir isteği çalışmaz
	cancel  context.CancelFunc // süren işleri ve okumayı keser
}

// revokedGrace sonunda eşleştirmesi kaldırılan kumandanın süren işleri kesilir; o arada kapanış
// nedeni karşı tarafa ulaşır.
const revokedGrace = time.Second

// closeRevoked nedeni bildirip bağlantıyı kapatır. Yanıtlamayan kumandanın bağlantısı en çok 5 sn
// sonra kesilir (websocket.Conn.Close); o sürede isteği çalışmaz.
func (c *conn) closeRevoked() {
	t := time.AfterFunc(revokedGrace, c.cancel)
	defer t.Stop()
	c.ws.Close(websocket.StatusPolicyViolation, "eşleştirme iptal edildi")
	c.cancel()
}

func (s *ControlServer) serveWS(w http.ResponseWriter, r *http.Request) { s.serveConn(w, r, false) }

func (s *ControlServer) serveConn(w http.ResponseWriter, r *http.Request, bluetooth bool) {
	ws, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	limit := int64(protocol.MaxMessageBytes)
	if bluetooth {
		limit = maxBluetoothMessage
	}
	ws.SetReadLimit(limit)
	ctx, cancel := context.WithCancel(r.Context())
	c := &conn{s: s, bluetooth: bluetooth, remote: r.RemoteAddr, wire: &wire{ws: ws, ctx: ctx, log: s.d.Log}, pcSem: make(chan struct{}, maxPCConcurrent), cancel: cancel}
	defer func() {
		c.mu.Lock()
		flow, clientID := c.flow, c.clientID
		c.mu.Unlock()
		if flow != nil {
			flow.Abort() // kopan bağlantının SAS akışı oturumu bitirir
		}
		cancel()
		c.stopGuestTimer()
		if s.d.Screen != nil {
			s.d.Screen.ConnClosed(c) // bu bağlantının açtığı yayın durur
		}
		if s.d.Gamepad != nil {
			s.d.Gamepad.ConnClosed(c)
		}
		if s.d.Support != nil {
			s.d.Support.ConnClosed(c)
		}
		c.releaseInput()
		if clientID != "" {
			s.reg.remove(clientID, c)
			if s.d.Authz != nil {
				s.d.Authz.Disconnected(remotePrefix + clientID)
			}
		}
		ws.CloseNow()
	}()
	c.loop()
}

func (c *conn) loop() {
	for {
		readCtx := c.ctx
		var cancel context.CancelFunc = func() {}
		c.mu.Lock()
		if !c.helloDone {
			readCtx, cancel = context.WithTimeout(c.ctx, c.s.d.HelloTimeout)
		}
		c.mu.Unlock()
		typ, data, err := c.ws.Read(readCtx)
		cancel()
		if err != nil {
			return // kapanış, zaman aşımı veya 1 MiB sınırı
		}
		if c.revoked.Load() {
			return
		}
		if !c.handle(typ, data) {
			c.ws.Close(websocket.StatusPolicyViolation, "protokol ihlali")
			return
		}
	}
}

// handle, tek mesajı işler; false dönerse bağlantı kapatılır.
func (c *conn) handle(typ websocket.MessageType, data []byte) bool {
	c.mu.Lock()
	helloDone := c.helloDone
	c.mu.Unlock()

	var msg protocol.Message
	err := errors.New("metin çerçevesi değil")
	if typ == websocket.MessageText && utf8.Valid(data) {
		msg, err = protocol.Decode(data)
	}
	if err != nil {
		c.sendError(0, newErr(protocol.CodeInvalidMessage, err.Error()))
		return helloDone
	}
	if msg.Kind != protocol.KindRequest {
		return helloDone // kumandadan yanıt/olay beklenmez; yok sayılır
	}
	if !helloDone && msg.Method != "hello" {
		c.sendError(msg.ID, newErr(protocol.CodeInvalidMessage, "ilk mesaj hello olmalı"))
		return false
	}

	level := remotePolicy[msg.Method] // tek kapı: listede olmayan çalışmaz
	if level == authz.Unlisted {
		c.sendError(msg.ID, unknownMethod(msg.Method))
		return true
	}
	if level >= authz.Paired {
		if err := c.requirePaired(); err != nil {
			c.sendError(msg.ID, err)
			return true
		}
		if c.bluetooth && bluetoothClosedMethod(msg.Method) {
			c.sendError(msg.ID, errTransport())
			return true
		}
		if c.ViewOnly() && !guestMethods[msg.Method] {
			c.sendError(msg.ID, errGuest())
			return true
		}
		c.startPC(msg, level)
		return true
	}
	if msg.Method == "pairing.confirm" {
		c.startConfirm(msg.ID)
		return true
	}
	result, rerr := c.dispatch(msg)
	if rerr != nil {
		c.sendError(msg.ID, rerr)
		return !rerr.closeAfter
	}
	c.sendResult(msg.ID, result)
	return true
}

func (c *conn) dispatch(msg protocol.Message) (any, *rpcError) {
	switch msg.Method {
	case "hello":
		return c.hello(msg.Params)
	case "pairing.claim":
		return c.claim(msg.Params)
	case "pairing.begin":
		return c.begin(msg.Params)
	case "pairing.reveal":
		return c.reveal(msg.Params)
	}
	return nil, unknownMethod(msg.Method)
}

func (c *conn) deviceInfo() map[string]any {
	res := map[string]any{
		"deviceId": c.s.d.ID.DeviceID, "deviceName": c.s.d.ID.DeviceName, "platform": "windows",
		"osVersion": c.s.d.OSVersion, "appVersion": c.s.d.AppVersion,
	}
	c.linkInfo(res)
	return res
}

func (c *conn) requirePaired() *rpcError {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.clientID == "" {
		return newErr(protocol.CodeUnauthorized, "bu cihaz eşleşmemiş")
	}
	return nil
}

func (c *conn) agentInfo() map[string]any {
	return map[string]any{
		"protocolVersion": protocol.Version, "deviceId": c.s.d.ID.DeviceID, "deviceName": c.s.d.ID.DeviceName,
		"platform": "windows", "appVersion": c.s.d.AppVersion,
	}
}

func (c *conn) hello(raw json.RawMessage) (any, *rpcError) {
	var p struct {
		ProtocolVersion int    `json:"protocolVersion"`
		Token           string `json:"token"`
	}
	if err := decodeParams(raw, &p); err != nil {
		err.closeAfter = true
		return nil, err
	}
	c.mu.Lock()
	already := c.helloDone
	c.mu.Unlock()
	if already {
		return nil, newErr(protocol.CodeInvalidParams, "hello zaten yapıldı")
	}
	if p.ProtocolVersion != protocol.Version {
		e := newErr(protocol.CodeUnsupportedVersion, "desteklenen protokol sürümü 1")
		e.closeAfter = true
		return nil, e
	}
	res := c.agentInfo()
	paired := false
	if p.Token != "" {
		if d, ok := c.s.d.Store.FindSession(p.Token); ok {
			c.markPaired(d)
			// Eşleştirme tam bu arada kaldırıldıysa closeClient bu bağlantıyı görmemiş olabilir.
			if _, still := c.s.d.Store.FindSession(p.Token); !still {
				c.revoked.Store(true)
				return nil, &rpcError{code: protocol.CodeUnauthorized, message: "eşleştirme iptal edildi", closeAfter: true}
			}
			_ = c.s.d.Store.Touch(d.ClientID, c.s.d.Now())
			paired = true
			putGuest(res, d)
		} else {
			res["tokenRejected"] = true
		}
	}
	c.mu.Lock()
	c.helloDone = true
	c.mu.Unlock()
	res["paired"] = paired
	return res, nil
}

func (c *conn) markPaired(d store.Device) {
	clientID := d.ClientID
	c.limitTo(d)
	c.mu.Lock()
	old := c.clientID
	c.clientID = clientID
	c.mu.Unlock()
	if old != clientID {
		if old != "" {
			c.s.reg.remove(old, c)
		}
		if m := c.s.d.Authz; m != nil {
			m.Connected(remotePrefix + clientID)
			if old != "" {
				m.Disconnected(remotePrefix + old)
			}
		}
	}
	c.s.reg.add(clientID, c)
	if c.s.d.Contact != nil && !d.Guest() {
		c.s.d.Contact(clientID, c.remote)
	}
}

type clientParams struct {
	ClientID   string `json:"clientId"`
	ClientName string `json:"clientName"`
	Platform   string `json:"platform"`
}

func (p clientParams) validate() (pairing.Client, *rpcError) {
	if p.ClientID == "" || len(p.ClientID) > 64 || p.ClientName == "" || len(p.ClientName) > 200 ||
		(p.Platform != "android" && p.Platform != "windows") {
		return pairing.Client{}, newErr(protocol.CodeInvalidParams, "clientId, clientName ve platform (android|windows) gerekli")
	}
	return pairing.Client{ID: p.ClientID, Name: p.ClientName, Platform: p.Platform}, nil
}

// complete, başarılı eşleştirmede token üretir, kaydeder ve bağlantıyı eşleşmiş yapar.
func (c *conn) complete(cl pairing.Client) (any, *rpcError) {
	tok, err := identity.RandomToken()
	if err != nil {
		return nil, newErr(protocol.CodeInternal, "token üretilemedi")
	}
	d, rerr := c.s.newDevice(cl)
	if rerr != nil {
		return nil, rerr
	}
	if err := c.s.d.Store.Add(d, tok); err != nil {
		c.s.d.Log.Error("eşleşmiş cihaz kaydedilemedi", "err", err)
		return nil, newErr(protocol.CodeInternal, "eşleştirme kaydedilemedi")
	}
	c.markPaired(d)
	c.s.d.Log.Info("cihaz eşleşti", "clientId", cl.ID, "name", cl.Name, "guest", d.Guest())
	res := map[string]any{"token": tok, "deviceId": c.s.d.ID.DeviceID, "deviceName": c.s.d.ID.DeviceName}
	if d.Guest() {
		putGuest(res, d)
		c.auditGuest("pairing.guest", guestDetail(cl.Guest))
	}
	return res, nil
}

func (c *conn) claim(raw json.RawMessage) (any, *rpcError) {
	var p struct {
		clientParams
		Secret string `json:"secret"`
	}
	if err := decodeParams(raw, &p); err != nil {
		return nil, err
	}
	cl, verr := p.validate()
	if verr != nil {
		return nil, verr
	}
	cl, err := c.s.d.Pairing.Claim(p.Secret, cl)
	if err != nil {
		return nil, pairingErr(err)
	}
	return c.complete(cl)
}

func (c *conn) begin(raw json.RawMessage) (any, *rpcError) {
	var p struct {
		clientParams
		Code string `json:"code"`
	}
	if err := decodeParams(raw, &p); err != nil {
		return nil, err
	}
	cl, verr := p.validate()
	if verr != nil {
		return nil, verr
	}
	flow, commit, err := c.s.d.Pairing.Begin(p.Code, cl)
	if err != nil {
		return nil, pairingErr(err)
	}
	c.mu.Lock()
	c.flow = flow
	c.mu.Unlock()
	return map[string]any{"commitment": base64.RawURLEncoding.EncodeToString(commit[:])}, nil
}

func (c *conn) reveal(raw json.RawMessage) (any, *rpcError) {
	var p struct {
		Nonce string `json:"nonce"`
	}
	if err := decodeParams(raw, &p); err != nil {
		return nil, err
	}
	c.mu.Lock()
	flow := c.flow
	c.mu.Unlock()
	if flow == nil {
		return nil, newErr(protocol.CodeInvalidParams, "önce pairing.begin çağrılmalı")
	}
	nc, err := base64.RawURLEncoding.DecodeString(p.Nonce)
	if err != nil || len(nc) != 32 {
		return nil, newErr(protocol.CodeInvalidParams, "nonce 32 bayt base64url olmalı")
	}
	na, _, perr := flow.Reveal(nc)
	if perr != nil {
		return nil, pairingErr(perr)
	}
	return map[string]any{"nonce": base64.RawURLEncoding.EncodeToString(na)}, nil
}

// startConfirm, PC onayını beklerken okuma döngüsünü bloklamamak için ayrı goroutine'de çalışır;
// böylece bağlantı koparsa döngü biter ve akış iptal edilir.
func (c *conn) startConfirm(id int64) {
	c.mu.Lock()
	flow := c.flow
	busy := c.confirming
	if flow != nil && !busy {
		c.confirming = true
	}
	c.mu.Unlock()
	if flow == nil || busy {
		c.sendError(id, newErr(protocol.CodeInvalidParams, "önce pairing.begin ve pairing.reveal çağrılmalı"))
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(c.ctx, c.s.d.ConfirmTimeout)
		defer cancel()
		cl, err := flow.Confirm(ctx)
		c.mu.Lock()
		c.flow, c.confirming = nil, false
		c.mu.Unlock()
		if err != nil {
			c.sendError(id, pairingErr(err))
			return
		}
		res, rerr := c.complete(cl)
		if rerr != nil {
			c.sendError(id, rerr)
			return
		}
		c.sendResult(id, res)
	}()
}
