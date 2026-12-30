package server

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"time"
	"unicode/utf8"

	"remotecontrol/windows-agent/internal/alerts"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/clipboard"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/netguard"
	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/process"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/session"
)

// maxPCConcurrent, bir bağlantıda aynı anda işlenen Faz 2 isteği sınırıdır;
// dolunca okuma döngüsü bekler (geri basınç).
const maxPCConcurrent = 8

// activeWindowTimeout, system.info'da yardımcıdan pencere başlığı bekleme sınırıdır.
const activeWindowTimeout = time.Second

const (
	capAvailable    = "available"
	capNoSession    = "no_session"
	capNoPermission = "no_permission"
	capUnsupported  = "unsupported"
)

func (s *ControlServer) helper() session.Helper {
	if s.d.Session == nil {
		return nil
	}
	return s.d.Session.Helper()
}

// capabilities, device.capabilities sonucunu üretir (protocol/README.md §5.2).
func (s *ControlServer) capabilities() map[string]any {
	h := s.helper()
	avail := func(ok bool) string {
		if ok {
			return capAvailable
		}
		return capUnsupported
	}
	sess := capNoSession
	if h != nil {
		sess = capAvailable
	}
	clip := capNoPermission
	if s.clipboardAllowed() {
		clip = sess
	}
	pw := avail(s.d.Power != nil)
	hib := avail(s.d.Power != nil && s.d.Power.HibernateAvailable())
	fsCap, recycleCap := capUnsupported, capUnsupported
	if s.d.FS != nil {
		fsCap, recycleCap = capAvailable, sess
	}
	stream := capUnsupported
	if s.d.Audio != nil {
		stream = sess
	}
	call := capUnsupported
	if s.d.Support != nil {
		call = sess
	}
	limits := avail(s.d.Balance != nil && s.d.Balance.Info().State != digitalbalance.StateAbsent) // ayrı kurulan motor (ADR-0099)
	var user any
	if h != nil {
		user = h.UserName()
	}
	return map[string]any{
		"capabilities": map[string]string{
			"power.shutdown": pw, "power.restart": pw, "power.sleep": pw, "power.hibernate": hib,
			"power.logoff": sess, "power.lock": sess,
			"admin.elevation": avail(s.d.Authz != nil),
			"admin.remote":    avail(s.d.Authz != nil && s.manage != nil),
			"admin.audit":     avail(s.d.Authz != nil && s.d.Authz.Audit() != nil),
			"lock.settings":   avail(s.lockable()),
			"system.info":     avail(s.d.SysInfo != nil),
			"process.list":    avail(s.d.Processes != nil), "process.kill": avail(s.d.Processes != nil),
			"process.watch": avail(s.d.Jobs != nil),
			"audio.volume":  sess, "audio.media": sess, "audio.stream": stream,
			"media.nowPlaying": sess,
			"input.keys":       sess, "input.send": sess, "pointer.show": sess,
			"app.launch": sess, "window.control": sess,
			"clipboard.read": clip, "clipboard.write": clip, "clipboard.imageRead": clip, "clipboard.imageWrite": clip,
			"notification.read": "unsupported", // yalnız telefon (ADR-0039)
			"backup.photos":     fsCap, "sync.folder": fsCap, "fs.read": fsCap, "fs.search": fsCap, "fs.write": fsCap, "fs.recycle": recycleCap,
			"message.chat":   avail(s.d.Messages != nil),
			"balance.limit":  avail(s.d.Balance != nil), // motor kurulu değilken de: bölüm bunu söyler
			"balance.app":    limits,
			"balance.extra":  limits, // ek süre isteği
			"balance.hours":  limits, // kullanım saatleri ve istisnalar
			"balance.dim":    limits, // karartma ve uyku eylemi
			"balance.shared": limits, // ortak hesap ve ebeveyn parolası
			"netguard":       avail(s.d.Netguard != nil && s.d.Netguard.Info().State != netguard.StateAbsent),
			"alerts.watch":   avail(s.d.Alerts != nil),
			"screen.view":    avail(s.screenAvailable()), "screen.control": avail(s.screenAvailable()),
			"screen.record":   avail(s.screenAvailable()), // izleyen kaydedebilir (ADR-0096)
			"gamepad.control": avail(s.d.Gamepad != nil),
			"support.call":    call, "support.video": call, "support.add": call,
		},
		"session": map[string]any{"active": h != nil, "user": user},
	}
}

// capabilitiesDirty yayını WatchCapabilities'e bırakır; yavaş bir bağlantı çağıranı bekletmez.
func (s *ControlServer) capabilitiesDirty() {
	select {
	case s.capsDirty <- struct{}{}:
	default: // bekleyen yayın güncel durumu taşıyacak
	}
}

// WatchCapabilities, yardımcı gelip gidince ya da ayar değişince eşleşmiş bağlantılara
// device.capabilitiesChanged yayar; ctx bitince döner.
func (s *ControlServer) WatchCapabilities(ctx context.Context) {
	var changes <-chan struct{}
	if s.d.Session != nil {
		changes = s.d.Session.Changes()
	}
	go s.notifyAllMessages()
	for {
		select {
		case <-ctx.Done():
			return
		case <-s.capsDirty:
			s.broadcastCapabilities()
		case <-changes:
			if s.d.Screen != nil {
				s.d.Screen.SessionChanged()
			}
			s.broadcastCapabilities()
			go s.notifyAllMessages() // yardımcı yokken gelen mesajlar
		}
	}
}

// broadcastCapabilities güncel yetenekleri eşleşmiş bağlantılara yayar.
func (s *ControlServer) broadcastCapabilities() {
	payload := s.capabilities()
	s.reg.each(func(c *conn) { c.sendEvent("device.capabilitiesChanged", c.forTransport(payload)) })
}

func (s *ControlServer) clipboardAllowed() bool {
	return s.d.AllowClipboard != nil && s.d.AllowClipboard()
}

// startPC, Faz 2 isteğini okuma döngüsünü bloklamadan işler.
func (c *conn) startPC(msg protocol.Message, level authz.Level) {
	select {
	case c.pcSem <- struct{}{}:
	case <-c.ctx.Done():
		return
	}
	go func() {
		defer func() { <-c.pcSem }()
		run := func() (any, *rpcError) {
			if c.revoked.Load() { // sırada ya da onay beklerken eşleştirme kaldırıldı
				return nil, newErr(protocol.CodeUnauthorized, "bu cihaz eşleşmemiş")
			}
			return c.dispatchPC(msg)
		}
		var res any
		var err *rpcError
		switch {
		case level == authz.Admin:
			res, err = guard(c.ctx, c.s.d.Authz, c.subject(), msg, c.s.auditDetail(msg), run)
		default:
			res, err = c.strictGuard(msg, run)
		}
		if err != nil {
			c.sendError(msg.ID, err)
			return
		}
		c.sendPC(msg.ID, res)
		if msg.Method == "admin.devices.revoke" {
			c.s.closeUnpaired(c.ClientID()) // kendi eşleşmesini kaldırdıysa yanıttan sonra kapanır
		}
	}()
}

func errUnavailable(msg string) *rpcError { return newErr(protocol.CodeUnavailable, msg) }

// JobWatcher, işlemlerin bitişini kumanda adına izler (alerts.Hub).
type JobWatcher interface {
	Watch(client string, pid uint32, name string) error
	Unwatch(client string, pid uint32)
	Watched(client string) []uint32
}

// watchProcess (process.watch) izlemeyi açar/kapatır; pid verilmezse yalnız izlenenleri döner.
func (c *conn) watchProcess(msg protocol.Message) (any, *rpcError) {
	jobs := c.s.d.Jobs
	if jobs == nil {
		return nil, errUnavailable("İşlem izleme bu cihazda yok")
	}
	var p struct {
		PID  *int64 `json:"pid"`
		Name string `json:"name"`
		On   bool   `json:"on"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	c.mu.Lock()
	client := c.clientID
	c.mu.Unlock()
	if p.PID != nil {
		if *p.PID <= 0 || *p.PID > 0xFFFFFFFF || len(p.Name) > 260 {
			return nil, newErr(protocol.CodeInvalidParams, "Geçersiz pid ya da name")
		}
		if p.On {
			switch err := jobs.Watch(client, uint32(*p.PID), p.Name); {
			case err == nil:
			case errors.Is(err, process.ErrNotFound), errors.Is(err, process.ErrChanged):
				return nil, newErr(protocol.CodeInvalidParams, "İşlem bitmiş; listeyi yenileyin")
			case errors.Is(err, alerts.ErrTooMany):
				return nil, newErr(protocol.CodeUnavailable, "Aynı anda en çok 20 işlem izlenebilir")
			default:
				return nil, newErr(protocol.CodePermissionDenied, "Bu işlem izlenemez")
			}
		} else {
			jobs.Unwatch(client, uint32(*p.PID))
		}
	}
	return map[string]any{"pids": jobs.Watched(client)}, nil
}

func (c *conn) requesterName() string {
	c.mu.Lock()
	id := c.clientID
	c.mu.Unlock()
	if d, ok := c.s.d.Store.ByID(id); ok {
		if d.Guest() {
			return d.Name + lang.T(" (misafir)", " (guest)")
		}
		return d.Name
	}
	return "Kumanda"
}

// helperCall, oturum yardımcısına iletir; yardımcının protokol hatası aynen döner.
func (c *conn) helperCall(ctx context.Context, method string, params any) (json.RawMessage, *rpcError) {
	return c.s.helperCall(ctx, method, params)
}

func (s *ControlServer) helperCall(ctx context.Context, method string, params any) (json.RawMessage, *rpcError) {
	h := s.helper()
	if h == nil {
		return nil, errUnavailable("Kullanıcı oturumu açık değil")
	}
	res, err := h.Call(ctx, method, params)
	if err != nil {
		var pe *protocol.Error
		if errors.As(err, &pe) {
			e := newErr(pe.Code, pe.Message)
			if len(pe.Data) > 0 {
				e.data = pe.Data
			}
			return nil, e
		}
		s.d.Log.Warn("oturum yardımcısı çağrısı başarısız", "method", method, "err", err)
		return nil, errUnavailable("Oturum yardımcısı yanıt vermedi")
	}
	return res, nil
}

func (c *conn) dispatchPC(msg protocol.Message) (any, *rpcError) {
	d := c.s.d
	if strings.HasPrefix(msg.Method, "elevation.") {
		return elevation(c.ctx, d.Authz, c.subject(), msg.Method, msg.Params)
	}
	if strings.HasPrefix(msg.Method, "admin.") {
		return c.manage(msg)
	}
	if strings.HasPrefix(msg.Method, "message.") {
		return c.s.message(c.ctx, c.ClientID(), c.subject(), msg)
	}
	if strings.HasPrefix(msg.Method, "balance.") {
		return c.s.balance(c.subject(), msg)
	}
	if strings.HasPrefix(msg.Method, "lock.") {
		return c.s.lock(c.subject(), c.ClientID(), msg)
	}
	if strings.HasPrefix(msg.Method, "netguard.") {
		return c.s.netguard(c.ctx, c.subject(), c.ClientID(), &c.guard, msg)
	}
	switch msg.Method {
	case "audit.list", "audit.verify":
		return auditCall(c.ctx, d.Authz, msg)
	case "device.info":
		return c.deviceInfo(), nil
	case "device.capabilities":
		return c.capabilities(), nil
	case "power.shutdown", "power.restart":
		if d.Power == nil {
			return nil, errUnavailable("Güç denetimi bu cihazda yok")
		}
		var p struct {
			DelaySeconds int  `json:"delaySeconds"`
			Force        bool `json:"force"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		action := power.ActionShutdown
		if msg.Method == "power.restart" {
			action = power.ActionRestart
		}
		at, err := d.Power.Schedule(action, time.Duration(p.DelaySeconds)*time.Second, p.Force, c.requesterName())
		if errors.Is(err, power.ErrInvalidDelay) {
			return nil, newErr(protocol.CodeInvalidParams, "delaySeconds 0-600 arasında olmalı")
		}
		if err != nil {
			d.Log.Error("kapatma başlatılamadı", "action", action, "err", err)
			return nil, newErr(protocol.CodeInternal, "Kapatma başlatılamadı")
		}
		d.Log.Info("kapatma zamanlandı", "action", action, "at", at, "force", p.Force, "by", c.requesterName())
		return map[string]any{"scheduledAt": at.Format(time.RFC3339)}, nil
	case "power.cancel":
		if d.Power == nil {
			return nil, errUnavailable("Güç denetimi bu cihazda yok")
		}
		ok, err := d.Power.Cancel()
		if err != nil {
			d.Log.Error("kapatma iptal edilemedi", "err", err)
			return nil, newErr(protocol.CodeInternal, "Kapatma iptal edilemedi")
		}
		return map[string]any{"cancelled": ok}, nil
	case "power.state":
		if d.Power == nil {
			return map[string]any{"pending": nil}, nil
		}
		p := d.Power.State()
		if p == nil {
			return map[string]any{"pending": nil}, nil
		}
		return map[string]any{"pending": map[string]any{"action": string(p.Action), "at": p.At.UTC().Format(time.RFC3339)}}, nil
	case "power.sleep", "power.hibernate":
		if d.Power == nil {
			return nil, errUnavailable("Güç denetimi bu cihazda yok")
		}
		if err := d.Power.Suspend(msg.Method == "power.hibernate"); err != nil {
			if errors.Is(err, power.ErrUnsupported) {
				return nil, errUnavailable("Hazırda bekletme bu bilgisayarda kapalı")
			}
			return nil, newErr(protocol.CodeInternal, "Uyku başlatılamadı")
		}
		return struct{}{}, nil
	case "power.logoff":
		var p struct {
			Force bool `json:"force"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		return c.helperCall(c.ctx, "session.logoff", map[string]bool{"force": p.Force})
	case "power.lock":
		return c.helperCall(c.ctx, "session.lock", nil)
	case "system.info":
		if d.SysInfo == nil {
			return nil, errUnavailable("Sistem bilgisi bu cihazda yok")
		}
		info, err := d.SysInfo.Collect(c.ctx)
		if err != nil {
			return nil, newErr(protocol.CodeInternal, "Sistem bilgisi alınamadı")
		}
		if c.s.helper() != nil {
			ctx, cancel := context.WithTimeout(c.ctx, activeWindowTimeout)
			raw, rerr := c.helperCall(ctx, "session.info", nil)
			cancel()
			if rerr == nil {
				var si struct {
					ActiveWindow *string `json:"activeWindow"`
				}
				if json.Unmarshal(raw, &si) == nil {
					info.ActiveWindow = si.ActiveWindow
				}
			}
		}
		return info, nil
	case "process.list":
		if d.Processes == nil {
			return nil, errUnavailable("İşlem listesi bu cihazda yok")
		}
		list, err := d.Processes.List(c.ctx)
		if err != nil {
			return nil, newErr(protocol.CodeInternal, "İşlemler listelenemedi")
		}
		return map[string]any{"processes": list}, nil
	case "process.kill":
		if d.Processes == nil {
			return nil, errUnavailable("İşlem sonlandırma bu cihazda yok")
		}
		var p struct {
			PID  *int64 `json:"pid"`
			Name string `json:"name"` // isteğe bağlı: listede görülen ad
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.PID == nil || *p.PID < 0 || *p.PID > 0xFFFFFFFF {
			return nil, newErr(protocol.CodeInvalidParams, "pid gerekli")
		}
		if len(p.Name) > 260 {
			return nil, newErr(protocol.CodeInvalidParams, "name en fazla 260 karakter")
		}
		err := d.Processes.Kill(uint32(*p.PID), p.Name)
		switch {
		case err == nil:
			d.Log.Info("işlem sonlandırıldı", "pid", *p.PID, "by", c.requesterName())
			return struct{}{}, nil
		case errors.Is(err, process.ErrProtected):
			return nil, newErr(protocol.CodePermissionDenied, "Bu işlem sonlandırılamaz (korunan veya kritik sistem işlemi)")
		case errors.Is(err, process.ErrAccessDenied):
			return nil, newErr(protocol.CodePermissionDenied, "Windows bu işlemin sonlandırılmasına izin vermedi")
		case errors.Is(err, process.ErrNotFound):
			return nil, newErr(protocol.CodeInvalidParams, "İşlem bulunamadı")
		case errors.Is(err, process.ErrChanged):
			return nil, newErr(protocol.CodeInvalidParams, "İşlem değişti; listeyi yenileyin")
		}
		d.Log.Error("işlem sonlandırılamadı", "pid", *p.PID, "err", err)
		return nil, newErr(protocol.CodeInternal, "İşlem sonlandırılamadı")
	case "process.watch":
		return c.watchProcess(msg)
	case "audio.get", "audio.set", "audio.mute", "audio.mediaKey", "app.list", "app.icons", "window.list", "window.activate",
		"pointer.move", "pointer.hide", "media.get", "media.control", "media.art":
		return c.helperCall(c.ctx, msg.Method, msg.Params)
	case "input.send":
		return c.sendInput(msg)
	case "app.launch", "window.close", "input.keys":
		if msg.Method == "input.keys" && c.s.prompting() {
			return nil, unavailableReason("Bilgisayarda onay sorusu açık", "prompting")
		}
		res, err := c.helperCall(c.ctx, msg.Method, msg.Params)
		if err == nil {
			c.s.logAppAction(msg, c.requesterName())
		}
		return res, err
	case "clipboard.watch":
		return c.watchClipboard()
	case "clipboard.get", "clipboard.set", "clipboard.image", "clipboard.setImage":
		return c.clipboard(msg)
	case "fs.roots", "fs.list", "fs.search", "fs.stat", "fs.mkdir", "fs.rename", "fs.delete":
		return c.dispatchFS(msg)
	case "screen.monitors", "screen.start", "screen.answer", "screen.configure", "screen.elevate", "screen.sendSas", "screen.record", "screen.stop":
		return c.dispatchScreen(msg)
	case "gamepad.status", "gamepad.start", "gamepad.answer", "gamepad.stop":
		return c.dispatchGamepad(msg)
	case "support.request", "support.add", "support.answer", "support.close", "support.end":
		return c.s.support(c, c.ClientID(), msg)
	}
	return nil, unknownMethod(msg.Method)
}

// clipboard izni denetler ve yardımcıya iletir. Günlüğe yalnız yön ve uzunluk yazılır.
func (c *conn) clipboard(msg protocol.Message) (any, *rpcError) {
	if !c.s.clipboardAllowed() {
		return nil, clipboardDenied()
	}
	var p struct {
		Text string `json:"text"`
	}
	if msg.Method == "clipboard.set" {
		// Kalan denetimler yardımcıdadır; büyük metin boruya verilmez.
		if json.Unmarshal(msg.Params, &p) != nil || len(p.Text) > clipboard.MaxBytes {
			return nil, newErr(protocol.CodeInvalidParams, "text en çok 128 KiB metin olmalı")
		}
	}
	res, err := c.helperCall(c.ctx, msg.Method, msg.Params)
	if err != nil {
		return nil, err
	}
	// İzin okuma sürerken kapatıldıysa metin gönderilmez.
	if !c.s.clipboardAllowed() {
		return nil, clipboardDenied()
	}
	if msg.Method == "clipboard.setImage" {
		var q struct {
			Offset int `json:"offset"`
			Size   int `json:"size"`
		}
		if json.Unmarshal(msg.Params, &q) == nil && q.Offset == 0 {
			c.s.d.Log.Info("pano görseli alınıyor", "bytes", q.Size, "by", c.requesterName())
		}
		return res, nil
	}
	if msg.Method == "clipboard.image" {
		var r struct {
			Size int `json:"size"`
		}
		var q struct {
			Offset int `json:"offset"`
		}
		if json.Unmarshal(res, &r) == nil && json.Unmarshal(msg.Params, &q) == nil && r.Size > 0 && q.Offset == 0 {
			c.s.d.Log.Info("pano görseli gönderiliyor", "bytes", r.Size, "by", c.requesterName())
		}
		return res, nil
	}
	if msg.Method == "clipboard.get" {
		_ = json.Unmarshal(res, &p)
	}
	if p.Text == "" { // boş ya da onay bekleyen pano: aktarım olmadı
		return res, nil
	}
	c.s.d.Log.Info("pano aktarımı", "method", msg.Method, "chars", utf8.RuneCountInString(p.Text), "by", c.requesterName())
	return res, nil
}

// logAppAction açılan uygulamanın kimliğini yazar; pencerenin yalnız kapatıldığı yazılır.
func (s *ControlServer) logAppAction(msg protocol.Message, by string) {
	if msg.Method == "input.keys" {
		// Tuşlar yazılmaz: kullanıcının ne yaptığı günlüğe girmez.
		s.d.Log.Info("kısayol tuşları gönderildi", "by", by)
		return
	}
	if msg.Method != "app.launch" {
		s.d.Log.Info("pencere kapatma istendi", "by", by)
		return
	}
	var p struct {
		ID string `json:"id"`
	}
	_ = json.Unmarshal(msg.Params, &p)
	s.d.Log.Info("uygulama açma istendi", "app", p.ID, "by", by)
}
