// Package server, ajanın ağ yüzünü uygular: dış kontrol kanalı (wss://…:47800/ws) ve
// yerel yönetim kanalı (ws://127.0.0.1:47801/admin). Sözleşme: protocol/README.md.
package server

import (
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/devicelock"
	"remotecontrol/windows-agent/internal/fsops"
	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/messaging"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/parent"
	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/process"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/session"
	"remotecontrol/windows-agent/internal/sharedtime"
	"remotecontrol/windows-agent/internal/store"
	"remotecontrol/windows-agent/internal/sysinfo"
)

// SessionGateway, kullanıcı oturumundaki yardımcıya erişimdir (session.Manager).
type SessionGateway interface {
	Helper() session.Helper
	Changes() <-chan struct{}
}

// ControlDeps, kontrol sunucusunun bağımlılıklarıdır. Sıfır süreler varsayılan alır.
type ControlDeps struct {
	ID             *identity.Identity
	Store          *store.PairedStore
	Pairing        *pairing.Manager
	Log            *slog.Logger
	Now            func() time.Time
	AppVersion     string
	OSVersion      string
	HelloTimeout   time.Duration // varsayılan 10 sn
	ConfirmTimeout time.Duration // varsayılan 120 sn

	// Faz 2 (nil olan özellik "unsupported" / oturum gerektirenler "no_session" bildirilir).
	Power     *power.Controller
	SysInfo   *sysinfo.Collector
	Processes *process.Manager
	Session   SessionGateway

	// Faz 3: dosya işlemleri (fs.*) ve /files aktarımı. FS nil ise dosya
	// yetenekleri "unsupported"; Files nil ise /files/ yolu yoktur.
	FS    *fsops.FS
	Files http.Handler

	// Audio, bilgisayarın sesini veren /audio/ yoludur (ADR-0047); nil → audio.stream "unsupported".
	Audio http.Handler

	// Alerts, uyarıları veren /alerts yoludur (ADR-0050); nil → alerts.watch "unsupported".
	Alerts http.Handler
	// Jobs işlem bitişini izler (process.watch); nil → "unsupported".
	Jobs JobWatcher

	// Contact, eşleşmiş kumandanın bağlandığı adresi bildirir (otomasyonlar, ADR-0055); nil olabilir.
	Contact func(clientID, remoteAddr string)

	// BluetoothAddress, bilgisayarın dinlenen Bluetooth adresidir (boş: dinlenmiyor); nil olabilir.
	BluetoothAddress func() string
	// LANAddress, ajanın yerel ağ adresidir; nil olabilir.
	LANAddress func() (host string, port int, err error)
	// BluetoothChanged, Bluetooth izni değişince çağrılır; nil olabilir.
	BluetoothChanged func()

	// AllowDirectCall, sormadan görüşme ayarıdır (ADR-0116); nil → hep sorulur.
	AllowDirectCall func() bool
	// AllowClipboard, pano paylaşımı iznidir (clipboard.*, ADR-0038); nil → izin yok.
	AllowClipboard func() bool

	// Faz 5: ekran yayını (screen.*). nil ya da FFmpeg yoksa screen.view/control "unsupported".
	Screen ScreenService

	// Authz, Yönetici Modu'dur (ADR-0063); nil → yönetici isteyen hiçbir iş yapılmaz.
	Authz *authz.Manager

	// Messages, mesaj deposudur (ADR-0066); nil → message.chat "unsupported".
	Messages *messaging.Store
	// MessageAlerts, okunmamış mesajı telefonun dinlediği uyarılara koyar (alerts.Hub); nil olabilir.
	MessageAlerts MessageAlerts

	// Balance, ayrı kurulan Dijital denge motorunun köprüsüdür (ADR-0099); nil → balance.limit "unsupported".
	Balance BalanceService
	// Parent ebeveyn parolası ve telefonların onay anahtarlarıdır; eklentiler kurulu olmasa da vardır.
	Parent *parent.Service
	// Shared iki bilgisayarın ortak süresidir (ADR-0112); nil → yok.
	Shared *sharedtime.Service
	// Lock ayar kilididir (ADR-0105); nil → lock.settings "unsupported".
	Lock *devicelock.Service
	// ClockAlerts, saat değişikliğini telefonlara bildirir (alerts.Hub); nil olabilir.
	ClockAlerts ClockAlerts

	// Faz 13: oyun kolu (gamepad.*); nil → gamepad.control "unsupported".
	Gamepad GamepadService

	// Netguard, ayrı kurulan Güvenlik ağı motorunun köprüsüdür (ADR-0085); nil → yok.
	Netguard NetguardService

	// Support, görüşmelerdir (ADR-0067); nil → support.call "unsupported".
	Support SupportService
}

// ControlServer, dış kontrol kanalıdır.
type ControlServer struct {
	d   ControlDeps
	reg *registry
	// capsDirty: yetenekler ayarla değişti, yayılacak.
	capsDirty chan struct{}
	clip      clipState
	notices   messageNotices
	// localElevation, yerel kanaldaki yetki değişimini iletir (NewAdminServer bağlar).
	localElevation func(id string, data map[string]any)
	// localEvent, olayı yerel kanaldaki uygulamalara iletir (NewAdminServer bağlar).
	localEvent func(event string, data any)
	quick      quickNonces
	// adminNonces Yönetici Modu'nu parmak iziyle açmak içindir.
	adminNonces quickNonces
	// guardNonces Güvenlik ağı sayfasını parmak iziyle açmak içindir.
	guardNonces quickNonces
	// manage, admin.* isteğini uzaktan çalıştırır (NewAdminServer bağlar).
	manage func(msg protocol.Message, clientID string) (any, *rpcError)
	// transfers, sıkı modda kesilebilecek süren HTTP istekleridir.
	transfers transferSet
}

// NewControlServer, varsayılanları doldurarak sunucuyu kurar.
func NewControlServer(d ControlDeps) *ControlServer {
	if d.HelloTimeout == 0 {
		d.HelloTimeout = 10 * time.Second
	}
	if d.ConfirmTimeout == 0 {
		d.ConfirmTimeout = 120 * time.Second
	}
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.Log == nil {
		d.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	s := &ControlServer{d: d, reg: newRegistry(), capsDirty: make(chan struct{}, 1)}
	if d.Authz != nil {
		d.Authz.SetChanged(s.elevationChanged)
	}
	return s
}

// Handler, /ws ve (varsa) /files/ yollarını sunar.
func (s *ControlServer) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", s.serveWS)
	if s.d.Files != nil {
		mux.Handle("/files/", s.strictHTTP(s.d.Files))
	}
	if s.d.Audio != nil {
		mux.Handle("/audio/", s.strictHTTP(s.d.Audio))
	}
	if s.d.Alerts != nil {
		mux.Handle("/alerts", s.d.Alerts)
	}
	if s.d.Shared != nil { // kendi anahtarı var; öbür bilgisayar kumanda değildir
		mux.Handle(sharedtime.Path, s.d.Shared)
	}
	return mux
}

// CloseClient, iptal edilen kumandanın yetkisini hemen bitirir ve bağlantılarını kapatır. Karşı tarafın
// kapanışını beklemez; çağrılmadan önce eşleştirme depodan silinmiş olmalıdır.
func (s *ControlServer) CloseClient(clientID string) {
	if s.d.Authz != nil {
		s.d.Authz.Revoke(remotePrefix + clientID)
	}
	if s.d.Gamepad != nil {
		// Karşı tarafın kapanışı beklenmeden: iptal edilen kumanda oyunu yönetmeyi sürdürmesin.
		s.d.Gamepad.RevokeClient(clientID, "")
	}
	s.transfers.cancel(clientID) // süren dosya aktarımı ve ses de biter
	// Yayın ve mikrofon, bağlantının kapanışını beklemesin.
	s.reg.each(func(c *conn) {
		if c.ClientID() != clientID {
			return
		}
		c.revoked.Store(true) // araya yeni yayın isteği girmesin
		if s.d.Screen != nil {
			s.d.Screen.ConnClosed(c)
		}
		if s.d.Support != nil {
			s.d.Support.ConnClosed(c)
		}
	})
	closed := s.reg.closeClient(clientID)
	if s.d.Gamepad != nil {
		// Bağlantı kapanırken araya giren kol açma isteği de geçersizdir.
		go func() {
			<-closed
			s.d.Gamepad.RevokeClient(clientID, "")
		}()
	}
}

// rpcError, işleyicilerin döndürdüğü protokol hatasıdır.
type rpcError struct {
	code, message string
	data          any
	closeAfter    bool
}

func (e *rpcError) Error() string { return e.code + ": " + e.message }

func newErr(code, msg string) *rpcError { return &rpcError{code: code, message: msg} }

// pairingErr, eşleştirme hatalarını protokol kodlarına eşler (protocol/README.md §5.1).
func pairingErr(err error) *rpcError {
	var wrong *pairing.WrongSecretError
	switch {
	case errors.As(err, &wrong):
		return &rpcError{code: protocol.CodeUnauthorized, message: err.Error(), data: map[string]int{"remainingAttempts": wrong.Remaining}}
	case errors.Is(err, pairing.ErrBusy), errors.Is(err, pairing.ErrTimeout):
		return newErr(protocol.CodeUnavailable, err.Error())
	case errors.Is(err, pairing.ErrBadState):
		return newErr(protocol.CodeInvalidParams, err.Error())
	case errors.Is(err, pairing.ErrNoSession), errors.Is(err, pairing.ErrExpired),
		errors.Is(err, pairing.ErrTooManyAttempts), errors.Is(err, pairing.ErrRejected):
		return newErr(protocol.CodeUnauthorized, err.Error())
	}
	return newErr(protocol.CodeInternal, "iç hata")
}

// decodeParams, params'ı v'ye çözer; hata invalid_params.
func decodeParams(raw json.RawMessage, v any) *rpcError {
	if err := json.Unmarshal(raw, v); err != nil {
		return newErr(protocol.CodeInvalidParams, "params çözülemedi: "+err.Error())
	}
	return nil
}
