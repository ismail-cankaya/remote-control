package server

import (
	"context"
	"crypto/subtle"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"maps"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/automation"
	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

// AdminDeps, yerel yönetim kanalının bağımlılıklarıdır (ADR-0019).
type AdminDeps struct {
	Token   string
	Pairing *pairing.Manager
	Store   *store.PairedStore
	Control *ControlServer
	ID      *identity.Identity
	Port    int // dinlenen dış kanal portu: QR URI'ye yazılır, ayarlarda gösterilir
	HostIP  func() (string, error)
	Log     *slog.Logger

	// Settings, admin.settings.* (Faz 5); nil ise unavailable.
	Settings SettingsStore
	// Automations, admin.automations.* (ADR-0055); nil ise unavailable.
	Automations *automation.Engine
}

// SettingsStore, PC'den değiştirilebilen ayarlardır (config.Settings).
type SettingsStore interface {
	ElevationMethod() string
	SetElevationMethod(m string) error
	AllowHiddenIndicator() bool
	SetAllowHiddenIndicator(v bool) error
	AllowSas() bool
	SetAllowSas(v bool) error // Windows ilkesini de değiştirir (sas.SetAllow)
	AllowClipboard() bool
	SetAllowClipboard(v bool) error
	AllowAudio() bool
	SetAllowAudio(v bool) error
	AllowDirectCall() bool
	SetAllowDirectCall(v bool) error
	AllowBluetooth() bool
	SetAllowBluetooth(v bool) error
	ElevationIdleMinutes() int
	SetElevationIdleMinutes(n int) error
	StrictMode() bool
	SetStrictMode(v bool) error
	Language() string
	SetLanguage(l string) error
}

// AdminServer, yalnız 127.0.0.1'e bağlanması gereken yönetim kanalıdır.
type AdminServer struct {
	d     AdminDeps
	mu    sync.Mutex
	conns map[*localConn]struct{}
	next  atomic.Int64    // bağlantı numarası (Yönetici Modu)
	dirty map[string]bool // yayılacak değişiklik olayları
	kick  chan struct{}
}

// NewAdminServer: dinleyiciyi loopback'e bağlamak çağıranın sorumluluğudur (agent.Run).
func NewAdminServer(d AdminDeps) *AdminServer {
	if d.Log == nil {
		d.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	a := &AdminServer{d: d, conns: map[*localConn]struct{}{}, dirty: map[string]bool{}, kick: make(chan struct{}, 1)}
	d.Control.localElevation = a.elevationChanged
	d.Control.manage = a.run
	d.Control.localEvent = func(event string, data any) {
		for _, c := range a.targets() {
			go c.sendEvent(event, data)
		}
	}
	return a
}

// Handler, /admin yolunu sunar; Bearer token yoksa/yanlışsa yükseltmeden önce 401.
func (a *AdminServer) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/admin", a.serve)
	return mux
}

// Run, eşleştirme olaylarını bağlı tüm yönetim istemcilerine yayar; ctx bitince döner.
func (a *AdminServer) Run(ctx context.Context) {
	go a.broadcast(ctx)
	for {
		select {
		case <-ctx.Done():
			return
		case ev := <-a.d.Pairing.Events():
			name, data := eventPayload(ev)
			for _, w := range a.targets() {
				w.sendEvent(name, data)
			}
			if ev.Kind == pairing.EventCompleted {
				a.changed(eventDevices)
				a.d.Control.guardRefresh()
			}
		}
	}
}

// ClipboardChanged, bu PC'de metin ya da görsel kopyalandığını yönetim istemcilerine (masaüstü uygulaması)
// bildirir. İçerik gitmez: uygulama kendi oturumunun panosunu okur, başka bir Windows
// kullanıcısının uygulaması metni göremez.
func (a *AdminServer) ClipboardChanged(kind string) {
	for _, w := range a.targets() {
		w.sendEvent("admin.clipboard.changed", map[string]any{"kind": kind})
	}
}

func (a *AdminServer) targets() []*localConn {
	a.mu.Lock()
	defer a.mu.Unlock()
	return slices.Collect(maps.Keys(a.conns))
}

func eventPayload(ev pairing.Event) (string, map[string]any) {
	switch ev.Kind {
	case pairing.EventSASPending:
		return "admin.pairing.sasPending", map[string]any{"sas": ev.SAS, "clientName": ev.Client.Name, "platform": ev.Client.Platform,
			"guest": ev.Client.Guest > 0}
	case pairing.EventCompleted:
		return "admin.pairing.completed", map[string]any{"clientId": ev.Client.ID, "name": ev.Client.Name}
	}
	return "admin.pairing.failed", map[string]any{"reason": ev.Reason}
}

func (a *AdminServer) authorized(r *http.Request) bool {
	got, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	return ok && a.d.Token != "" && subtle.ConstantTimeCompare([]byte(got), []byte(a.d.Token)) == 1
}

func (a *AdminServer) serve(w http.ResponseWriter, r *http.Request) {
	if !a.authorized(r) {
		http.Error(w, "yetkisiz", http.StatusUnauthorized)
		return
	}
	ws, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	defer ws.CloseNow()
	ws.SetReadLimit(protocol.MaxMessageBytes)
	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	wr := a.newLocalConn(&wire{ws: ws, ctx: ctx, log: a.d.Log})
	if m := a.d.Control.d.Authz; m != nil {
		m.Connected(wr.subject.ID)
		defer m.Disconnected(wr.subject.ID)
	}
	a.mu.Lock()
	a.conns[wr] = struct{}{}
	a.mu.Unlock()
	defer func() {
		a.mu.Lock()
		delete(a.conns, wr)
		a.mu.Unlock()
		if sup := a.d.Control.d.Support; sup != nil {
			sup.ConnClosed(wr)
		}
	}()
	for {
		typ, data, err := ws.Read(ctx)
		if err != nil {
			return
		}
		if typ != websocket.MessageText {
			wr.sendError(0, newErr(protocol.CodeInvalidMessage, "metin çerçevesi değil"))
			continue
		}
		msg, err := protocol.Decode(data)
		if err != nil {
			wr.sendError(0, newErr(protocol.CodeInvalidMessage, err.Error()))
			continue
		}
		if msg.Kind != protocol.KindRequest {
			continue
		}
		if msg.Method == "elevation.begin" { // PC'deki soru yanıtlanana kadar öteki istekler sürsün
			go func() {
				res, rerr := a.dispatch(ctx, wr, msg)
				wr.reply(msg.ID, res, rerr)
			}()
			continue
		}
		res, rerr := a.dispatch(ctx, wr, msg)
		wr.reply(msg.ID, res, rerr)
	}
}

// dispatch isteği seviyesine göre geçirir; listede olmayan çalışmaz.
func (a *AdminServer) dispatch(ctx context.Context, c *localConn, msg protocol.Message) (any, *rpcError) {
	m := a.d.Control.d.Authz
	switch localPolicy[msg.Method] {
	case authz.Paired:
		if strings.HasPrefix(msg.Method, "elevation.") {
			return elevation(ctx, m, c.subject, msg.Method, msg.Params)
		}
		if strings.HasPrefix(msg.Method, "message.") {
			return a.d.Control.message(ctx, "", c.subject, msg)
		}
		if strings.HasPrefix(msg.Method, "balance.") {
			return a.d.Control.balance(c.subject, msg)
		}
		if strings.HasPrefix(msg.Method, "lock.") {
			return a.d.Control.lock(c.subject, "", msg)
		}
		if strings.HasPrefix(msg.Method, "support.") {
			return a.d.Control.support(c, "", msg)
		}
		if strings.HasPrefix(msg.Method, "netguard.") {
			return a.d.Control.netguard(ctx, c.subject, "", &c.guard, msg)
		}
		return a.run(msg, "")
	case authz.Admin:
		return guard(ctx, m, c.subject, msg, a.d.Control.auditDetail(msg), func() (any, *rpcError) {
			if strings.HasPrefix(msg.Method, "balance.") {
				return a.d.Control.balance(c.subject, msg)
			}
			if strings.HasPrefix(msg.Method, "lock.") {
				return a.d.Control.lock(c.subject, "", msg)
			}
			if msg.Method == "admin.devices.revoke" && a.d.Control.keepsManager(c.subject.ID, msg) {
				return nil, errLocked("Kilidi yöneten cihazı kaldırmak için ebeveyn parolası gerekli")
			}
			return a.run(msg, "")
		})
	}
	return nil, unknownMethod(msg.Method)
}

// run isteği çalıştırır; remote: isteği gönderen kumanda, yerel kanalda boş.
func (a *AdminServer) run(msg protocol.Message, remote string) (any, *rpcError) {
	switch msg.Method {
	case "audit.list", "audit.verify":
		return auditCall(context.Background(), a.d.Control.d.Authz, msg)
	case "admin.pairing.start":
		var p struct {
			GuestMinutes *int `json:"guestMinutes"`
		}
		if len(msg.Params) > 0 {
			if err := decodeParams(msg.Params, &p); err != nil {
				return nil, err
			}
		}
		guest, err := guestDuration(p.GuestMinutes)
		if err != nil {
			return nil, err
		}
		return a.start(guest)
	case "admin.pairing.cancel":
		a.d.Pairing.Cancel()
		return map[string]any{}, nil
	case "admin.pairing.decide":
		var p struct {
			Approve *bool `json:"approve"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Approve == nil {
			return nil, newErr(protocol.CodeInvalidParams, "approve gerekli")
		}
		if err := a.d.Pairing.Decide(*p.Approve); err != nil {
			return nil, newErr(protocol.CodeInvalidParams, "onay bekleyen eşleştirme yok")
		}
		return map[string]any{}, nil
	case "admin.settings.get", "admin.settings.set":
		return a.settings(msg, remote != "")
	case "admin.language.set":
		return a.setLanguage(msg)
	case "admin.devices.list":
		devs := []map[string]any{}
		for _, d := range a.d.Store.All() {
			dev := map[string]any{
				"clientId": d.ClientID, "name": d.Name, "platform": d.Platform,
				"pairedAt": d.PairedAt.UTC().Format(time.RFC3339), "lastSeenAt": d.LastSeenAt.UTC().Format(time.RFC3339),
			}
			putGuest(dev, d)
			devs = append(devs, dev)
		}
		return map[string]any{"devices": devs}, nil
	case "admin.devices.revoke":
		var p struct {
			ClientID string `json:"clientId"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		ok, err := a.d.Store.Remove(p.ClientID)
		if err != nil {
			a.d.Log.Error("cihaz iptali kaydedilemedi", "err", err)
			return nil, newErr(protocol.CodeInternal, "iptal kaydedilemedi")
		}
		if !ok {
			return nil, newErr(protocol.CodeInvalidParams, "cihaz bulunamadı")
		}
		if p.ClientID != remote { // kendini kaldıran kumandanın bağlantısı yanıttan sonra kapanır
			a.d.Control.CloseClient(p.ClientID)
		}
		a.d.Control.forgetMessages(p.ClientID)
		if l := a.d.Control.d.Lock; l != nil {
			if err := l.Forget(p.ClientID); err != nil {
				a.d.Log.Error("kilit yöneticisi silinemedi", "err", err)
			}
		}
		a.d.Control.guardRefresh() // yöneticiyse görevi biter
		a.changed(eventDevices)
		a.d.Log.Info("cihaz eşleştirmesi iptal edildi", "clientId", p.ClientID)
		return map[string]any{}, nil
	}
	switch msg.Method {
	case "admin.power.cancel":
		p := a.d.Control.d.Power
		if p == nil {
			return nil, newErr(protocol.CodeUnavailable, "güç denetimi yok")
		}
		ok, err := p.Cancel()
		if err != nil {
			a.d.Log.Error("kapatma iptal edilemedi", "err", err)
			return nil, newErr(protocol.CodeInternal, "iptal edilemedi")
		}
		return map[string]any{"cancelled": ok}, nil
	case "admin.automations.list", "admin.automations.save", "admin.automations.remove", "admin.automations.history":
		return a.automations(msg)
	}
	return nil, unknownMethod(msg.Method)
}

func (a *AdminServer) automations(msg protocol.Message) (any, *rpcError) {
	e := a.d.Automations
	if e == nil {
		return nil, newErr(protocol.CodeUnavailable, "otomasyonlar kullanılamıyor")
	}
	var err error
	switch msg.Method {
	case "admin.automations.history":
		return map[string]any{"entries": e.History()}, nil
	case "admin.automations.save":
		var p struct {
			Rule automation.Rule `json:"rule"`
		}
		if perr := decodeParams(msg.Params, &p); perr != nil {
			return nil, perr
		}
		err = e.Save(p.Rule)
		a.changed(eventAutomations)
	case "admin.automations.remove":
		var p struct {
			ID string `json:"id"`
		}
		if perr := decodeParams(msg.Params, &p); perr != nil {
			return nil, perr
		}
		err = e.Remove(p.ID)
		a.changed(eventAutomations)
	}
	switch {
	case errors.Is(err, automation.ErrInvalid), errors.Is(err, automation.ErrTooMany):
		return nil, newErr(protocol.CodeInvalidParams, err.Error())
	case err != nil:
		a.d.Log.Error("otomasyon kaydedilemedi", "err", err)
		return nil, newErr(protocol.CodeInternal, "otomasyon kaydedilemedi")
	}
	presence := map[string]string{}
	for _, d := range a.d.Store.List() {
		presence[d.ClientID] = e.Presence(d.ClientID)
	}
	res := map[string]any{"rules": e.Rules(), "presence": presence, "battery": e.HasBattery()}
	if pw := a.d.Control.d.Power; pw != nil {
		if p := pw.State(); p != nil {
			res["shutdownAt"] = p.At.UTC().Format(time.RFC3339)
		}
	}
	return res, nil
}

func (a *AdminServer) start(guest time.Duration) (any, *rpcError) {
	if guest > 0 && a.d.Control.strict() { // sıkı modda uzaktan her işlem Yönetici Modu ister; misafir onu açamaz
		return nil, unavailableReason("Sıkı mod açıkken misafir alınamaz", "strict")
	}
	host, err := a.d.HostIP()
	if err != nil {
		return nil, newErr(protocol.CodeUnavailable, "ağ adresi bulunamadı: "+err.Error())
	}
	o, err := a.d.Pairing.StartGuest(guest)
	if err != nil {
		return nil, newErr(protocol.CodeInternal, "eşleştirme başlatılamadı")
	}
	return map[string]any{
		"code":      o.Code,
		"qrUri":     QRUri(host, a.d.Port, a.d.ID, o.QRSecret),
		"expiresAt": o.ExpiresAt.UTC().Format(time.RFC3339),
	}, nil
}

// QRUri, protocol/README.md §7 biçimindeki eşleştirme URI'sidir (6 haneli kodu içermez).
func QRUri(host string, port int, id *identity.Identity, secret string) string {
	return fmt.Sprintf("rcontrol://pair?v=1&host=%s&port=%d&id=%s&fp=%s&s=%s&name=%s",
		url.QueryEscape(host), port, url.QueryEscape(id.DeviceID), id.FingerprintHex(),
		url.QueryEscape(secret), url.QueryEscape(id.DeviceName))
}
