package server

import (
	"encoding/json"
	"net/http"
	"strings"

	"remotecontrol/windows-agent/internal/protocol"
)

const (
	transportLAN       = "lan"
	transportBluetooth = "bluetooth"

	// maxBluetoothMessage, yavaş hatta tek mesaj sınırıdır (ADR-0042 §7).
	maxBluetoothMessage = 256 << 10

	// capTransport: özellik var ama bu yoldan (Bluetooth) kullanılamaz.
	capTransport = "transport_unsupported"
)

// bluetoothClosedCaps, Bluetooth'ta kapalı yeteneklerdir (ADR-0042 §6).
var bluetoothClosedCaps = []string{
	"audio.stream", "backup.photos", "sync.folder", "fs.read", "fs.search", "fs.write", "fs.recycle", "screen.view", "screen.control", "screen.record",
	"gamepad.control", "support.call", "support.video", "support.add", "clipboard.imageRead", "clipboard.imageWrite",
}

func bluetoothClosedMethod(m string) bool {
	return strings.HasPrefix(m, "fs.") || strings.HasPrefix(m, "screen.") || strings.HasPrefix(m, "gamepad.") ||
		strings.HasPrefix(m, "support.") ||
		m == "clipboard.image" || m == "clipboard.setImage" || m == "media.art"
}

// BluetoothHandler, Bluetooth'tan gelen bağlantıların kapısıdır: kısıtlı /ws ve küçük yanıtlı /alerts.
func (s *ControlServer) BluetoothHandler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) { s.serveConn(w, r, true) })
	if s.d.Alerts != nil {
		mux.Handle("/alerts", s.d.Alerts)
	}
	mux.HandleFunc("/", func(w http.ResponseWriter, _ *http.Request) {
		http.Error(w, "Bluetooth bağlantısında kullanılamaz", http.StatusForbidden)
	})
	return mux
}

// OnBluetooth, kumandanın şu an Bluetooth'tan bağlı olup olmadığıdır.
func (s *ControlServer) OnBluetooth(clientID string) bool {
	found := false
	s.reg.each(func(c *conn) {
		c.mu.Lock()
		defer c.mu.Unlock()
		found = found || c.bluetooth && c.clientID == clientID
	})
	return found
}

// capabilities, bu bağlantının yetenekleridir: yola göre süzülür.
func (c *conn) capabilities() map[string]any { return c.forTransport(c.s.capabilities()) }

func (c *conn) forTransport(all map[string]any) map[string]any {
	res := c.byTransport(all)
	if c.ViewOnly() {
		return guestCapabilities(res)
	}
	return res
}

func (c *conn) byTransport(all map[string]any) map[string]any {
	res := map[string]any{"capabilities": all["capabilities"], "session": all["session"], "transport": transportLAN}
	if !c.bluetooth {
		return res
	}
	res["transport"] = transportBluetooth
	caps := map[string]string{}
	for k, v := range all["capabilities"].(map[string]string) {
		caps[k] = v
	}
	for _, k := range bluetoothClosedCaps {
		if caps[k] != capUnsupported { // bilgisayarda hiç yoksa Wi-Fi de çözmez
			caps[k] = capTransport
		}
	}
	res["capabilities"] = caps
	return res
}

func errTransport() *rpcError {
	return newErr(protocol.CodeTransportUnsupported, "Bu özellik Bluetooth bağlantısında kullanılamaz; Wi-Fi gerekir")
}

// sendPC, sonucu yollar; Bluetooth'ta sınırı aşan yanıt hataya döner, bağlantı sürer.
func (c *conn) sendPC(id int64, v any) {
	if c.bluetooth {
		if b, err := json.Marshal(v); err == nil && len(b) > maxBluetoothMessage-1024 {
			c.sendError(id, newErr(protocol.CodeTooLarge, "Yanıt Bluetooth için çok büyük; Wi-Fi gerekir"))
			return
		}
	}
	c.sendResult(id, v)
}

// linkInfo, kumandanın öteki yolu da öğrenmesi içindir (device.info).
func (c *conn) linkInfo(res map[string]any) {
	if f := c.s.d.BluetoothAddress; f != nil {
		if a := f(); a != "" {
			res["bluetoothAddress"] = a
		}
	}
	if f := c.s.d.LANAddress; f != nil {
		if host, port, err := f(); err == nil {
			res["lanAddress"] = map[string]any{"host": host, "port": port}
		}
	}
}
