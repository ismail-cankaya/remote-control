package server

import (
	"context"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/config"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/version"
)

// Ayarlar, eşleşmiş cihazlar ve otomasyonlar iki kanalda aynı metotlarla yönetilir
// (protocol/README.md §5.20, ADR-0065). Uzaktan hepsi Yönetici Modu ister; ayarları okumak istemez.
func init() {
	remotePolicy.Add(authz.Paired, "admin.settings.get")
	remotePolicy.Add(authz.Admin, "admin.settings.set", "admin.devices.list", "admin.devices.revoke",
		"admin.automations.list", "admin.automations.history", "admin.automations.save", "admin.automations.remove")
}

// quietReads sayfa her tazelendiğinde gelir; izin verileni günlüğe yazılmaz, reddedileni yazılır.
var quietReads = methodSet("admin.devices.list", "admin.automations.list", "admin.automations.history")

// Değişiklik olayları; içerik taşımayanı alan taraf listeyi yeniden okur.
const (
	eventSettings    = "admin.settings.changed"
	eventDevices     = "admin.devices.changed"
	eventAutomations = "admin.automations.changed"
	eventStrict      = "elevation.changed"
)

type settingsParams struct {
	ElevationMethod      *string `json:"elevationMethod"`
	AllowHiddenIndicator *bool   `json:"allowHiddenIndicator"`
	AllowSas             *bool   `json:"allowSas"`
	AllowClipboard       *bool   `json:"allowClipboard"`
	AllowAudio           *bool   `json:"allowAudio"`
	AllowDirectCall      *bool   `json:"allowDirectCall"`
	AllowBluetooth       *bool   `json:"allowBluetooth"`
	StrictMode           *bool   `json:"strictMode"`
	ElevationIdleMinutes *int    `json:"elevationIdleMinutes"`
}

// names verilen ayarların adlarıdır; pcOnly: aralarında yalnız bilgisayardan değişen var.
func (p settingsParams) names() (names []string, pcOnly bool) {
	for _, f := range []struct {
		name  string
		given bool
		pc    bool
	}{
		{"elevationMethod", p.ElevationMethod != nil, true},
		{"allowHiddenIndicator", p.AllowHiddenIndicator != nil, true},
		{"allowSas", p.AllowSas != nil, true},
		{"allowAudio", p.AllowAudio != nil, true},
		{"allowDirectCall", p.AllowDirectCall != nil, true},
		{"strictMode", p.StrictMode != nil, true},
		{"allowClipboard", p.AllowClipboard != nil, false},
		{"allowBluetooth", p.AllowBluetooth != nil, false},
		{"elevationIdleMinutes", p.ElevationIdleMinutes != nil, false},
	} {
		if f.given {
			names = append(names, f.name)
			pcOnly = pcOnly || f.pc
		}
	}
	return names, pcOnly
}

// settingsDetail günlüğe yazılacak ayar adlarıdır; değerler yazılmaz.
func settingsDetail(msg protocol.Message) string {
	var p settingsParams
	if msg.Method != "admin.settings.set" || decodeParams(msg.Params, &p) != nil {
		return ""
	}
	names, _ := p.names()
	return strings.Join(names, ",")
}

// settings ayarları okur ya da değiştirir. remote: istek kumandadan geldi.
func (a *AdminServer) settings(msg protocol.Message, remote bool) (any, *rpcError) {
	if a.d.Settings == nil {
		return nil, newErr(protocol.CodeUnavailable, "ayarlar kullanılamıyor")
	}
	if msg.Method == "admin.settings.set" {
		var p settingsParams
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if err := a.applySettings(p, remote); err != nil {
			return nil, err
		}
	}
	return a.settingsMap(), nil
}

func (a *AdminServer) settingsMap() map[string]any {
	s := a.d.Settings
	return map[string]any{
		"elevationMethod":      s.ElevationMethod(),
		"allowHiddenIndicator": s.AllowHiddenIndicator(),
		"allowSas":             s.AllowSas(),
		"allowClipboard":       s.AllowClipboard(),
		"allowAudio":           s.AllowAudio(),
		"allowDirectCall":      s.AllowDirectCall(),
		"allowBluetooth":       s.AllowBluetooth(),
		"strictMode":           s.StrictMode(),
		"elevationIdleMinutes": s.ElevationIdleMinutes(),
		"language":             s.Language(),
		"deviceId":             a.d.ID.DeviceID,
		"port":                 a.d.Port,
		"appVersion":           version.Version,
	}
}

func (a *AdminServer) applySettings(p settingsParams, remote bool) *rpcError {
	names, pcOnly := p.names()
	if len(names) == 0 {
		return newErr(protocol.CodeInvalidParams, "en az bir ayar gerekli")
	}
	if remote && pcOnly {
		return &rpcError{code: protocol.CodePermissionDenied, message: "Bu ayar yalnız bilgisayardan değiştirilir",
			data: map[string]string{"reason": "pc_only"}}
	}
	if p.ElevationMethod != nil && !config.ValidElevationMethod(*p.ElevationMethod) {
		return newErr(protocol.CodeInvalidParams, "elevationMethod password ya da prompt olmalı")
	}
	if n := p.ElevationIdleMinutes; n != nil && !config.ValidElevationIdle(*n) {
		return newErr(protocol.CodeInvalidParams, "elevationIdleMinutes 5, 10, 15, 30 ya da 60 olmalı")
	}
	s, c := a.d.Settings, a.d.Control
	// Yarıda kalan değişiklik de bildirilir.
	defer a.changed(eventSettings)
	for _, f := range []*rpcError{
		apply(a, "elevationIdleMinutes", p.ElevationIdleMinutes, s.SetElevationIdleMinutes, nil),
		apply(a, "elevationMethod", p.ElevationMethod, s.SetElevationMethod, nil),
		apply(a, "allowHiddenIndicator", p.AllowHiddenIndicator, s.SetAllowHiddenIndicator, nil),
		apply(a, "allowSas", p.AllowSas, s.SetAllowSas, nil),
		apply(a, "allowAudio", p.AllowAudio, s.SetAllowAudio, nil),
		apply(a, "allowDirectCall", p.AllowDirectCall, s.SetAllowDirectCall, nil),
		apply(a, "allowBluetooth", p.AllowBluetooth, s.SetAllowBluetooth, c.d.BluetoothChanged),
		apply(a, "allowClipboard", p.AllowClipboard, s.SetAllowClipboard, c.capabilitiesDirty),
		apply(a, "strictMode", p.StrictMode, s.SetStrictMode, func() {
			c.enforceStrictAll()
			a.changed(eventStrict)
		}),
	} {
		if f != nil {
			return f
		}
	}
	return nil
}

// setLanguage ajanın bu bilgisayarda gösterdiği yazıların dilini değiştirir (ADR-0093). Yalnız
// yerel kanaldadır ve Yönetici Modu istemez: hiçbir izni değiştirmez.
func (a *AdminServer) setLanguage(msg protocol.Message) (any, *rpcError) {
	if a.d.Settings == nil {
		return nil, newErr(protocol.CodeUnavailable, "ayarlar kullanılamıyor")
	}
	var p struct {
		Language string `json:"language"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	if !lang.Valid(p.Language) {
		return nil, newErr(protocol.CodeInvalidParams, "language tr ya da en olmalı")
	}
	if p.Language != a.d.Settings.Language() {
		if err := apply(a, "language", &p.Language, a.d.Settings.SetLanguage, func() { a.d.Control.useLanguage(p.Language) }); err != nil {
			return nil, err
		}
		a.changed(eventSettings)
	}
	return a.settingsMap(), nil
}

// useLanguage dili bu süreçte ve açık oturum yardımcısında değiştirir. Sonradan başlayan
// yardımcı dili komut satırından alır.
func (s *ControlServer) useLanguage(l string) {
	lang.Set(l)
	if s.d.Balance != nil {
		s.d.Balance.Refresh()
	}
	h := s.helper()
	if h == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if _, err := h.Call(ctx, "language.set", map[string]string{"language": l}); err != nil {
		s.d.Log.Warn("oturum yardımcısının dili değişmedi", "err", err)
	}
}

// apply verilmişse tek ayarı kaydeder, sonra after'ı çalıştırır.
func apply[T any](a *AdminServer, name string, v *T, set func(T) error, after func()) *rpcError {
	if v == nil {
		return nil
	}
	if err := set(*v); err != nil {
		a.d.Log.Error("ayar kaydedilemedi", "setting", name, "err", err)
		return newErr(protocol.CodeInternal, "ayar kaydedilemedi")
	}
	a.d.Log.Info("ayar değişti", "setting", name, "value", *v)
	if after != nil {
		after()
	}
	return nil
}

// changed olayı yayılacaklara ekler; yavaş bir bağlantı ayarı değiştireni bekletmez.
func (a *AdminServer) changed(event string) {
	a.mu.Lock()
	a.dirty[event] = true
	a.mu.Unlock()
	select {
	case a.kick <- struct{}{}:
	default:
	}
}

// broadcast değişiklikleri güncel durumla iki kanala yayar; ctx bitince döner.
func (a *AdminServer) broadcast(ctx context.Context) {
	for {
		select {
		case <-ctx.Done():
			return
		case <-a.kick:
		}
		a.mu.Lock()
		dirty := a.dirty
		a.dirty = map[string]bool{}
		a.mu.Unlock()
		for event := range dirty {
			if event == eventStrict {
				a.d.Control.announceStrict()
				continue
			}
			var data any = struct{}{}
			if event == eventSettings {
				data = a.settingsMap()
			}
			for _, w := range a.targets() {
				w.sendEvent(event, data)
			}
			a.d.Control.reg.each(func(c *conn) { c.sendEvent(event, data) })
		}
	}
}

// manage uzaktan gelen admin.* isteğini çalıştırır.
func (c *conn) manage(msg protocol.Message) (any, *rpcError) {
	if c.s.manage == nil {
		return nil, newErr(protocol.CodeUnavailable, "ayarlar kullanılamıyor")
	}
	return c.s.manage(msg, c.ClientID())
}

// closeUnpaired eşleşmesi kaldırılmış kumandanın bağlantılarını kapatır.
func (s *ControlServer) closeUnpaired(clientID string) {
	for _, d := range s.d.Store.List() {
		if d.ClientID == clientID {
			return
		}
	}
	s.CloseClient(clientID)
}
