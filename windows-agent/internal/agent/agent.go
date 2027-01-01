// Package agent, ajanın parçalarını birleştirir: güvenli veri klasörü, ayarlar, kimlik,
// eşleşmiş cihazlar, kontrol ve yönetim dinleyicileri, mDNS duyurusu.
package agent

import (
	"context"
	"crypto/rand"
	"crypto/tls"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"golang.org/x/sys/windows/registry"

	"remotecontrol/windows-agent/internal/alerts"
	"remotecontrol/windows-agent/internal/audio"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/automation"
	"remotecontrol/windows-agent/internal/bluetooth"
	"remotecontrol/windows-agent/internal/config"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/discovery"
	"remotecontrol/windows-agent/internal/gamepad"
	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/messaging"
	"remotecontrol/windows-agent/internal/netguard"
	"remotecontrol/windows-agent/internal/netutil"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/process"
	"remotecontrol/windows-agent/internal/sas"
	"remotecontrol/windows-agent/internal/screen"
	"remotecontrol/windows-agent/internal/secdir"
	"remotecontrol/windows-agent/internal/server"
	"remotecontrol/windows-agent/internal/session"
	"remotecontrol/windows-agent/internal/store"
	"remotecontrol/windows-agent/internal/support"
	"remotecontrol/windows-agent/internal/sysinfo"
	"remotecontrol/windows-agent/internal/transfer"
	"remotecontrol/windows-agent/internal/version"
)

// Options, ajanın çalışma ayarlarıdır. Boş adresler config.json'dan gelir.
type Options struct {
	DataDir        string
	SecDir         secdir.Options
	ListenAddr     string // varsayılan ":<port>"
	AdminAddr      string // varsayılan "127.0.0.1:<adminPort>"; loopback olmak zorunda
	DisableMDNS    bool
	ConfirmTimeout time.Duration
	OnReady        func(Ready) // dinleyiciler açıldıktan sonra çağrılır

	// DisableBluetooth, Bluetooth dinleyicisini açmaz (rc-testagent ve testler).
	DisableBluetooth bool

	// DryRunPower, güç eylemlerini yalnız loglar (rc-testagent ve testler).
	DryRunPower bool
	// HelperExe, oturum yardımcısı (rc-session.exe) yolu; boşsa oturum yöneticisi
	// çalışmaz ve oturum gerektiren yetenekler "no_session" bildirilir.
	HelperExe string
	// SessionEvents, servisin SessionChange bildirimleridir (nil olabilir).
	SessionEvents <-chan struct{}

	// ScreenFake, ekran yayınını sahte yardımcıyla açar (yalnız rc-testagent).
	ScreenFake bool
	// FakeElevation, Windows parolası yerine sabit sınama parolasını kabul eder (yalnız rc-testagent).
	FakeElevation bool
	// GamepadFake, oyun kolunu sürücüsüz sahtesiyle açar (yalnız rc-testagent).
	GamepadFake bool
	// SupportFake, görüşmeyi her isteği onaylayan sahte masaüstüyle açar; bilet buraya verilir
	// (yalnız rc-testagent).
	SupportFake func(ticket string)

	// BalanceAddr doluysa Dijital denge motoru bu TCP adresindedir (yalnız rc-testagent).
	BalanceAddr string

	// NetguardAddr doluysa Güvenlik ağı motoru bu TCP adresindedir (yalnız rc-testagent).
	NetguardAddr string

	// DisableFS, dosya erişimini (fs.* ve /files) kapatır; yetenekler "unsupported".
	DisableFS bool
	// FSAllowed boş değilse dosya erişimi yalnız bu kökler altındadır (rc-testagent).
	FSAllowed []string
}

// transferCleanupInterval, eski .rcpart dosyalarının temizlenme sıklığıdır.
const transferCleanupInterval = 24 * time.Hour

// powerOS, güç eylemlerinin işletim sistemi katmanını seçer.
func (o Options) powerOS(log *slog.Logger) power.OS {
	if o.DryRunPower {
		return power.DryRunOS{Log: log}
	}
	return power.WindowsOS{}
}

// Ready, dinleyiciler açıldığında bildirilen bilgilerdir (rc-testagent ve testler için).
type Ready struct {
	Port, AdminPort int
	Identity        *identity.Identity
	AdminToken      string
	Pairing         *pairing.Manager
}

// Run, ctx iptal edilene kadar ajanı çalıştırır; iptalde dinleyicileri ve açık bağlantıları
// en fazla 5 sn içinde kapatıp nil döner. Başlangıç hataları hemen döner.
func Run(ctx context.Context, log *slog.Logger, opt Options) error {
	if err := secdir.Ensure(opt.DataDir, opt.SecDir); err != nil {
		return err
	}
	settings, err := config.OpenSettings(filepath.Join(opt.DataDir, "config.json"))
	if err != nil {
		return err
	}
	cfg, err := config.Load(filepath.Join(opt.DataDir, "config.json"))
	if err != nil {
		return err
	}
	id, err := identity.LoadOrCreate(opt.DataDir)
	if err != nil {
		return err
	}
	st, err := store.Open(filepath.Join(opt.DataDir, "paired.json"))
	if err != nil {
		return err
	}
	adminToken, err := identity.LoadOrCreateAdminToken(opt.DataDir)
	if err != nil {
		return err
	}
	listenAddr := opt.ListenAddr
	if listenAddr == "" {
		listenAddr = ":" + strconv.Itoa(cfg.Port)
	}
	adminAddr := opt.AdminAddr
	if adminAddr == "" {
		adminAddr = "127.0.0.1:" + strconv.Itoa(cfg.AdminPort)
	}
	if host, _, err := net.SplitHostPort(adminAddr); err != nil || !net.ParseIP(host).IsLoopback() {
		return fmt.Errorf("yönetim kanalı yalnız loopback adresine bağlanabilir: %q", adminAddr)
	}

	ln, err := tls.Listen("tcp", listenAddr, &tls.Config{Certificates: []tls.Certificate{id.Cert}, MinVersion: tls.VersionTLS12})
	if err != nil {
		return fmt.Errorf("dış kanal dinlenemedi (%s): %w", listenAddr, err)
	}
	aln, err := net.Listen("tcp", adminAddr)
	if err != nil {
		ln.Close()
		return fmt.Errorf("yönetim kanalı dinlenemedi (%s): %w", adminAddr, err)
	}
	port := ln.Addr().(*net.TCPAddr).Port

	pm := pairing.NewManager(id.Fingerprint, time.Now, rand.Reader)
	var bg sync.WaitGroup
	defer bg.Wait() // oturum yardımcısı durdurulmadan dönme (cancel'dan sonra çalışır)
	runCtx, cancel := context.WithCancel(ctx)
	defer cancel()

	osVersion := OSVersion()
	deps := server.ControlDeps{
		ID: id, Store: st, Pairing: pm, Log: log, AppVersion: version.Version,
		OSVersion: osVersion, ConfirmTimeout: opt.ConfirmTimeout,
		Power:     power.NewController(opt.powerOS(log), nil, nil),
		SysInfo:   sysinfo.NewCollector(osVersion),
		Processes: process.NewManager(nil),
	}
	if !opt.DisableFS {
		deps.FS = fileSystem(opt)
		files := transfer.New(deps.FS, func(tok string) (string, bool) {
			d, ok := st.FindByToken(tok)
			return d.ClientID, ok
		}, transfer.Options{IndexPath: filepath.Join(opt.DataDir, "uploads.json"), Log: log})
		deps.Files = files
		bg.Add(1)
		go func() {
			defer bg.Done()
			t := time.NewTicker(transferCleanupInterval)
			defer t.Stop()
			for {
				if err := files.Cleanup(); err != nil {
					log.Warn("yarım yükleme temizliği", "err", err)
				}
				select {
				case <-runCtx.Done():
					return
				case <-t.C:
				}
			}
		}()
	}
	deps.AllowClipboard = settings.AllowClipboard
	deps.AllowDirectCall = settings.AllowDirectCall
	var calls *support.Manager  // görüşmeler; yalnız yardımcıyla
	var screens *screen.Manager // aşağıda kurulur; onay sorusunu o sorar
	lim := &limits{}
	guardAlert := func([]string, string) {}
	az, data, closeDB := openAuthz(opt, settings, func(ctx context.Context, viewer string) error {
		if screens == nil {
			return authz.ErrNoSession
		}
		return screens.ConfirmOnPC(ctx, viewer)
	}, lim, log)
	defer closeDB()
	deps.Authz = az
	if data != nil {
		if deps.Messages, err = messaging.Open(data, nil); err != nil {
			log.Error("mesajlar açılamadı", "err", err)
		} else {
			bg.Add(1)
			go func() {
				defer bg.Done()
				deps.Messages.Run(runCtx, func() (ids []string) {
					for _, d := range st.List() {
						ids = append(ids, d.ClientID)
					}
					return ids
				}, func(n int64, err error) { log.Info("süresi dolan mesajlar silindi", "count", n, "err", err) })
			}()
		}
	}
	if l := az.Audit(); l != nil {
		bg.Add(1)
		go func() {
			defer bg.Done()
			l.RunCleanup(runCtx, func(n int64, err error) {
				log.Info("süresi dolan denetim kayıtları silindi", "count", n, "err", err)
			})
		}()
	}
	deps.LANAddress = func() (string, int, error) {
		if ip := ln.Addr().(*net.TCPAddr).IP; !ip.IsUnspecified() { // yalnız bu adres dinleniyor
			return ip.String(), port, nil
		}
		host, err := netutil.PrimaryIPv4()
		return host, port, err
	}
	var hub *bluetooth.Hub
	if !opt.DisableBluetooth {
		hub = bluetooth.NewHub(bluetooth.Options{
			Listen: func() (net.Listener, error) {
				l, err := bluetooth.Listen(id.DeviceName)
				if err != nil {
					return nil, err
				}
				return l, nil
			},
			Radio: bluetooth.RadioOn, Allowed: settings.AllowBluetooth, Log: log,
		})
		deps.BluetoothAddress, deps.BluetoothChanged = hub.LocalAddress, hub.Changed
	}
	// Motor sunucudan önce açılır; sunucu aşağıda kurulunca yazılır.
	var control *server.ControlServer
	near := func(id string) bool { return control.OnBluetooth(id) }
	engineStart := make(chan struct{})
	lang.Set(settings.Language())
	var adminSettings server.SettingsStore = settings
	var automations *automation.Engine
	if opt.HelperExe != "" {
		adminSettings = sasSettings{settings, sas.RegistryPolicy{}}
		if err := sas.Sync(settings, sas.RegistryPolicy{}); err != nil {
			log.Warn("Ctrl+Alt+Del ilkesi uygulanamadı", "err", err)
		}
		m := session.NewManager(session.WindowsPlatform{}, opt.HelperExe, log, nil)
		deps.Session = m
		al := alerts.New(alerts.Options{
			Auth: func(tok string) (string, bool) {
				d, ok := st.FindByToken(tok)
				return d.ClientID, ok
			},
			Disks: sysinfo.FixedDisks, Battery: sysinfo.Power, WaitExit: process.WaitExit, Log: log,
			HideText: az.Strict,
		})
		guardAlert = al.GuardAlert
		deps.Alerts, deps.Jobs, deps.MessageAlerts, deps.ClockAlerts = al, al, al, al
		bg.Add(1)
		go func() { defer bg.Done(); al.Run(runCtx) }()
		auto, err := openAutomations(opt.DataDir, near, st, m, deps.Power, al, log)
		if err != nil {
			// Bozuk dosya uzaktan kontrolü durdurmasın.
			log.Error("otomasyonlar açılamadı", "err", err)
		} else {
			automations = auto
			deps.Contact = auto.Contact
			deps.Alerts = contacting(al, st, auto)
			bg.Add(1)
			go func() { defer bg.Done(); <-engineStart; auto.Run(runCtx) }()
		}
		deps.Audio = audio.New(audio.Options{
			Auth: func(tok string) (string, string, bool) {
				d, ok := st.FindByToken(tok)
				return d.ClientID, d.Name, ok
			},
			Helper: func() audio.Caller {
				if h := m.Helper(); h != nil {
					return h
				}
				return nil
			},
			Allowed: settings.AllowAudio, Log: log,
			Paused: func() bool { return calls != nil && calls.Active() },
		})
		bg.Add(1)
		go func() { defer bg.Done(); m.Run(runCtx) }()
		sm := newScreenManager(opt.HelperExe, m, settings, log)
		screens = sm
		deps.Screen = sm
		defer sm.StopAll()
		calls = support.New(support.Options{
			Helper: func() support.Caller {
				if h := m.Helper(); h != nil {
					return h
				}
				return nil
			},
			Prompt: sm.Prompt, Watched: sm.SetWatched, Record: server.SupportRecord(az), Log: log,
		})
		deps.Support = calls
		defer calls.Stop()
		gm := newGamepadManager(m, log, func() bool { return az.Prompting() || calls.Prompting() })
		deps.Gamepad = gm
		defer gm.StopAll()
		if opt.SessionEvents != nil {
			go func() {
				for {
					select {
					case <-runCtx.Done():
						return
					case <-opt.SessionEvents:
						m.Notify()
						az.SessionChanged()
						sm.SessionChanged()
						select {
						case <-engineStart: // sunucu kuruldu
							control.LockChanged() // ekrandaki hesap değişmiş olabilir
						default:
						}
					}
				}
			}()
		}
	}
	if opt.ScreenFake {
		sm := screen.NewFakeManager(settings.ElevationMethod, log)
		screens = sm
		deps.Screen = sm
		defer sm.StopAll()
	}
	if opt.SupportFake != nil {
		calls = support.NewFakeManager(opt.SupportFake, server.SupportRecord(az), log)
		deps.Support = calls
		defer calls.Stop()
	}
	if opt.GamepadFake {
		gm := gamepad.NewFakeManager(log)
		deps.Gamepad = gm
		defer gm.StopAll()
	}
	if data != nil {
		hooks := balanceHooks{ // köprü, sunucu kurulduktan sonra çalışır
			event:   func(e digitalbalance.Event) { control.BalanceEvent(e) },
			changed: func() { control.BalanceChanged() }, state: func() {
				control.BalanceState()
				if lim.shared != nil {
					lim.shared.Kick() // motor yeni geldi
				}
			},
		}
		if err := lim.open(opt, data, az, func() bool { return len(st.List()) > 0 }, hooks, log); err != nil {
			log.Error("ebeveyn parolası açılamadı; Dijital denge kapalı", "err", err)
		} else {
			deps.Parent, deps.Balance = lim.parent, lim.balance
			if err := lim.openLock(opt, data, func() { control.LockChanged() }); err != nil {
				log.Error("ayar kilidi açılamadı", "err", err)
			}
			deps.Lock = lim.lock
			if err := lim.openShared(data, id, deps.LANAddress, func() { control.BalanceChanged() }, log); err != nil {
				log.Error("ortak süre açılamadı", "err", err)
				lim.shared = nil
			}
			deps.Shared = lim.shared
		}
	}
	var guard *netguard.Bridge
	if opt.HelperExe != "" || opt.NetguardAddr != "" {
		guard = netguard.New(netguardOptions(opt, st, deps.Balance, guardAlert, func(to []string) { control.NetguardChanged(to) }, log))
		deps.Netguard = guard
	}
	control = server.NewControlServer(deps)
	close(engineStart)
	admin := server.NewAdminServer(server.AdminDeps{
		Token: adminToken, Pairing: pm, Store: st, Control: control, ID: id,
		Port: port, HostIP: netutil.PrimaryIPv4, Log: log, Settings: adminSettings, Automations: automations,
	})

	if guard != nil {
		bg.Add(1)
		go func() { defer bg.Done(); guard.Run(runCtx) }()
	}
	if b := lim.balance; b != nil {
		done := make(chan struct{})
		go func() { defer close(done); b.Run(runCtx) }()
		defer func() { cancel(); <-done }() // veritabanı kapanmadan bitsin
		if lim.shared != nil {
			sent := make(chan struct{})
			go func() { defer close(sent); lim.shared.Run(runCtx) }()
			defer func() { cancel(); <-sent }()
		}
	}

	// BaseContext: WebSocket'e yükseltilen bağlantılar Shutdown'da izlenmez; istek bağlamı
	// runCtx'ten türediği için iptalde onlar da kapanır.
	base := func(net.Listener) context.Context { return runCtx }
	servers := []*http.Server{
		{Handler: control.Handler(), BaseContext: base, ReadHeaderTimeout: 10 * time.Second},
		{Handler: admin.Handler(), BaseContext: base, ReadHeaderTimeout: 10 * time.Second},
	}
	listeners := []net.Listener{ln, aln}
	if hub != nil {
		servers = append(servers, &http.Server{Handler: control.BluetoothHandler(), BaseContext: base, ReadHeaderTimeout: 20 * time.Second})
		listeners = append(listeners, tls.NewListener(hub, &tls.Config{Certificates: []tls.Certificate{id.Cert}, MinVersion: tls.VersionTLS12}))
		bg.Add(1)
		go func() { defer bg.Done(); hub.Run(runCtx) }()
	}
	errc := make(chan error, len(listeners))
	for i, l := range listeners {
		go func(s *http.Server, l net.Listener) {
			if err := s.Serve(l); !errors.Is(err, http.ErrServerClosed) && runCtx.Err() == nil {
				errc <- err
			}
		}(servers[i], l)
	}
	go admin.Run(runCtx)
	go control.WatchCapabilities(runCtx)
	go control.WatchClipboard(runCtx, admin.ClipboardChanged)
	if !opt.DisableMDNS {
		go func() {
			info := discovery.Info{DeviceID: id.DeviceID, Name: id.DeviceName, Fingerprint: id.FingerprintHex()}
			if err := discovery.Announce(runCtx, info, port); err != nil {
				log.Warn("mDNS duyurusu başlatılamadı (elle IP ile ekleme çalışır)", "err", err)
			}
		}()
	}
	log.Info("ajan dinliyor", "port", port, "adminAddr", aln.Addr().String(), "deviceId", id.DeviceID, "fingerprint", id.FingerprintHex())
	if opt.OnReady != nil {
		opt.OnReady(Ready{Port: port, AdminPort: aln.Addr().(*net.TCPAddr).Port, Identity: id, AdminToken: adminToken, Pairing: pm})
	}

	var runErr error
	select {
	case <-ctx.Done():
	case runErr = <-errc:
		log.Error("dinleyici durdu", "err", runErr)
	}
	cancel()
	shutCtx, shutCancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer shutCancel()
	for _, s := range servers {
		_ = s.Shutdown(shutCtx)
	}
	return runErr
}

// OSVersion, "Windows 11 Pro (26200)" biçiminde sürüm metni döner.
func OSVersion() string {
	k, err := registry.OpenKey(registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows NT\CurrentVersion`, registry.QUERY_VALUE)
	if err != nil {
		return "Windows"
	}
	defer k.Close()
	name, _, _ := k.GetStringValue("ProductName")
	build, _, _ := k.GetStringValue("CurrentBuild")
	if b, err := strconv.Atoi(build); err == nil && b >= 22000 {
		name = strings.Replace(name, "Windows 10", "Windows 11", 1) // ProductName Windows 11'de de "Windows 10" der
	}
	if name == "" {
		name = "Windows"
	}
	if build != "" {
		name += " (" + build + ")"
	}
	return name
}
