package server

import (
	"fmt"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

// Misafir (ADR-0097): süreli, yalnız ekranı izleyebilen kumanda. Depo misafiri yalnız FindSession, All
// ve ByID ile verir; öteki yollar (/files, /audio, /alerts, mesaj, otomasyon, Güvenlik ağı) onu görmez.

const (
	guestMin = 5 * time.Minute
	guestMax = 24 * time.Hour

	reasonGuest        = "guest"
	reasonGuestExpired = "guest_expired"
)

// guestMethods misafirin çağırabildiği metotlardır; listede olmayan yeni metot kendiliğinden kapalıdır.
var guestMethods = methodSet("device.info", "device.capabilities",
	"screen.monitors", "screen.start", "screen.answer", "screen.configure", "screen.cursor", "screen.stop")

func errGuest() *rpcError {
	return &rpcError{code: protocol.CodePermissionDenied, message: "Misafir yalnız ekranı izleyebilir",
		data: map[string]string{"reason": reasonGuest}}
}

// guestEvent, misafire giden olaylardır; ötekiler (denge, ayar, yetki) gitmez.
func guestEvent(name string) bool {
	return name == "screen.stopped" || name == "screen.cursor" || name == "device.capabilitiesChanged"
}

// ViewOnly, conn'u yayın sahibi (screen.Owner) yapar: misafirin fare ve klavyesi işlenmez.
func (c *conn) ViewOnly() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.guestTimer != nil
}

// sendEvent, misafire yalnız izin verilen olayları yollar.
func (c *conn) sendEvent(name string, data any) {
	if c.ViewOnly() && !guestEvent(name) {
		return
	}
	c.wire.sendEvent(name, data)
}

// limitTo, bağlantıyı cihazın süresine bağlar; tam eşleşmede eski misafir sınırı kalkar. Kayıtlı
// bağlantı olmadan önce çağrılır.
func (c *conn) limitTo(d store.Device) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.guestTimer != nil {
		c.guestTimer.Stop()
		c.guestTimer = nil
	}
	if d.Guest() {
		c.guestTimer = time.AfterFunc(d.GuestUntil.Sub(c.s.d.Now()), func() { c.guestExpired(d.ClientID) })
	}
}

func (c *conn) stopGuestTimer() {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.guestTimer != nil {
		c.guestTimer.Stop() // alan dolu kalır: kapanan bağlantı misafir olmaktan çıkmaz
	}
}

// guestExpired süresi dolan misafirin kaydını siler, yayınını ve bağlantısını bitirir.
func (c *conn) guestExpired(clientID string) {
	if !c.ViewOnly() || c.revoked.Swap(true) {
		return
	}
	if _, err := c.s.d.Store.RemoveGuest(clientID); err != nil {
		c.s.d.Log.Error("süresi dolan misafir silinemedi", "err", err)
	}
	if c.s.d.Screen != nil {
		c.s.d.Screen.Revoke(c, reasonGuestExpired)
	}
	c.s.d.Log.Info("misafirin süresi doldu", "clientId", clientID)
	if f := c.s.localEvent; f != nil {
		f(eventDevices, struct{}{})
	}
	time.Sleep(guestGoodbye) // yayının bitiş nedeni karşıya ulaşsın
	c.closeRevoked()
}

const guestGoodbye = 300 * time.Millisecond

// guestCapabilities yalnız ekran izlemeyi açık bırakır; Windows kullanıcısının adı da gitmez.
func guestCapabilities(res map[string]any) map[string]any {
	caps := map[string]string{}
	for k, v := range res["capabilities"].(map[string]string) {
		if k != "screen.view" {
			v = capUnsupported
		}
		caps[k] = v
	}
	active := false
	if s, ok := res["session"].(map[string]any); ok {
		active, _ = s["active"].(bool)
	}
	return map[string]any{"capabilities": caps, "transport": res["transport"], "guest": true,
		"session": map[string]any{"active": active, "user": nil}}
}

// putGuest yanıta misafirin bitiş zamanını yazar.
func putGuest(res map[string]any, d store.Device) {
	if d.Guest() {
		res["guestUntil"] = d.GuestUntil.UTC().Format(time.RFC3339)
	}
}

// auditGuest misafirin gelişini ve izlemeye başlamasını denetim günlüğüne yazar.
func (c *conn) auditGuest(action, detail string) {
	if m := c.s.d.Authz; m != nil {
		m.Record(c.subject(), action, audit.ResultAllowed, detail)
	}
}

func guestDetail(d time.Duration) string { return fmt.Sprintf("%d dk", int(d/time.Minute)) }

// guestDuration `guestMinutes` alanını denetler; verilmediyse 0 (tam eşleşme).
func guestDuration(minutes *int) (time.Duration, *rpcError) {
	if minutes == nil {
		return 0, nil
	}
	d := time.Duration(*minutes) * time.Minute
	if *minutes < int(guestMin/time.Minute) || *minutes > int(guestMax/time.Minute) {
		return 0, newErr(protocol.CodeInvalidParams, "guestMinutes 5-1440 arasında olmalı")
	}
	return d, nil
}

// newDevice eşleşen kumandanın kaydıdır. Tam eşleşmiş cihaz misafir koduyla yetkisini yitirmez ve
// kimliğini bilen biri onun yerine geçemez.
func (s *ControlServer) newDevice(cl pairing.Client) (store.Device, *rpcError) {
	now := s.d.Now()
	d := store.Device{ClientID: cl.ID, Name: cl.Name, Platform: cl.Platform, PairedAt: now, LastSeenAt: now}
	if cl.Guest > 0 {
		if old, ok := s.d.Store.ByID(cl.ID); ok && !old.Guest() {
			return d, &rpcError{code: protocol.CodeInvalidParams, message: "Bu cihaz zaten eşleşmiş; misafir kodu gerekmez",
				data: map[string]string{"reason": "already_paired"}}
		}
		until := now.Add(cl.Guest).Truncate(time.Second)
		d.GuestUntil = &until
		d.Name = strings.TrimSpace(d.Name)
	}
	return d, nil
}
