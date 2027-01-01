package agent

import (
	"context"
	"io"
	"log/slog"
	"net"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/devicelock"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/discovery"
	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/parent"
	"remotecontrol/windows-agent/internal/server"
	"remotecontrol/windows-agent/internal/sharedtime"
)

// limits, Dijital dengenin sınırlarını ve ebeveyn parolasını yetki kapısına bağlar; ikisi açılmadan
// önce ve veritabanı açılamazsa kural yoktur.
type limits struct {
	parent   *parent.Service
	balance  *digitalbalance.Bridge
	accounts func() ([]parent.Account, error)
	lock     *devicelock.Service
	shared   *sharedtime.Service
}

// balanceHooks motorun haberlerini sunucuya verir.
type balanceHooks struct {
	event          func(digitalbalance.Event)
	changed, state func()
}

// open ebeveyn parolasını ve Dijital denge motorunun köprüsünü bu bilgisayara bağlar
// (ADR-0099).
func (l *limits) open(opt Options, d *db.DB, az *authz.Manager, paired func() bool, h balanceHooks, log *slog.Logger) error {
	if _, err := parent.Moved(d); err != nil { // tabloları hazırlar
		return err
	}
	o := parent.Options{DB: d, Try: az.Try, Windows: authz.LogonAdmin, Accounts: parent.Accounts, Paired: paired}
	if opt.FakeElevation {
		o.Windows, o.Accounts = fakeWindows, fakeAccounts
	}
	// Köprü sınırları parola hizmetine, parola hizmeti durumunu köprüye verir.
	o.Limits = lazyLimits{l}
	o.Changed = func() { l.balance.Refresh() }
	p, err := parent.Open(o)
	if err != nil {
		return err
	}
	var programs []string
	if opt.HelperExe != "" {
		programs = []string{filepath.Dir(opt.HelperExe)}
	}
	bo := digitalbalance.Options{
		Dial: digitalbalance.Dial, Installed: digitalbalance.Installed, Log: log,
		File: filepath.Join(opt.DataDir, "balance-accounts.json"),
		Host: func() digitalbalance.Host {
			st := p.State()
			return digitalbalance.Host{ParentSet: st.Set, Opener: st.Account, Revision: st.Revision, Language: lang.Code(), Programs: programs}
		},
		Moved:    func() (bool, error) { return parent.Moved(d) },
		SetMoved: func() error { return parent.SetMoved(d) },
		Export:   func() (any, error) { return parent.Export(d) },
		Old: func() (out digitalbalance.Accounts) {
			list, err := parent.OldAccounts(d)
			if err != nil {
				log.Error("eski süre sınırları okunamadı", "err", err)
			}
			for _, a := range list {
				out.List = append(out.List, digitalbalance.Account{SID: a.SID, Name: a.Name, Kid: a.Kid, Limited: a.Limited, Shared: a.Shared})
				out.Any = out.Any || a.Rules
			}
			return out
		},
		Verify: server.VerifyScreen(p),
		Event:  h.event, Changed: h.changed, StateChanged: h.state,
	}
	if opt.HelperExe == "" { // deneme ajanı: yalnız verilen motor
		bo.Installed = func() bool { return opt.BalanceAddr != "" }
		bo.Dial = func(ctx context.Context) (io.ReadWriteCloser, error) {
			if opt.BalanceAddr == "" {
				return nil, digitalbalance.ErrNoEngine
			}
			var nd net.Dialer
			return nd.DialContext(ctx, "tcp", opt.BalanceAddr)
		}
	}
	l.parent, l.balance, l.accounts = p, digitalbalance.New(bo), o.Accounts
	return nil
}

// openLock ayar kilidini açar (ADR-0105); ebeveyn parolası açıldıktan sonra çağrılır.
func (l *limits) openLock(opt Options, d *db.DB, changed func()) (err error) {
	l.lock, err = devicelock.Open(devicelock.Options{DB: d, Accounts: l.accounts, Changed: changed, Handed: l.balance.Handed,
		Console: func() (string, error) {
			user, err := opt.consoleUser()
			if err != nil {
				return "", err
			}
			return parent.SIDOf(user)
		}})
	return err
}

// openShared iki bilgisayarın ortak süresini açar (ADR-0112).
func (l *limits) openShared(d *db.DB, id *identity.Identity, lan func() (string, int, error), changed func(), log *slog.Logger) (err error) {
	l.shared, err = sharedtime.Open(sharedtime.Options{DB: d, Log: log, Changed: changed, Find: discovery.Find,
		Self: func() (sharedtime.Peer, error) {
			host, port, err := lan()
			return sharedtime.Peer{ID: id.DeviceID, Name: id.DeviceName, Host: host, Port: port, Fingerprint: id.FingerprintHex()}, err
		},
		Exchange: l.balance.Exchange,
		Known: func(sid string) bool {
			return slices.ContainsFunc(l.balance.Accounts(), func(a digitalbalance.Account) bool { return a.SID == sid })
		}})
	return err
}

func (l *limits) lockedBy(subject string) (string, bool) {
	if l.lock == nil {
		return "", false
	}
	return l.lock.LockedBy(server.ClientOf(subject))
}

// permitted: izin yalnız bilgisayarın başındakinedir.
func (l *limits) permitted(subject string) bool {
	return l.lock != nil && server.ClientOf(subject) == "" && l.lock.Permitted() > 0
}

// lazyLimits: köprü parola hizmetinden sonra kurulur.
type lazyLimits struct{ l *limits }

func (z lazyLimits) Limited(sid string) bool { return z.l.balance.Limited(sid) }
func (z lazyLimits) Shared(sid string) bool  { return z.l.balance.Shared(sid) }
func (z lazyLimits) NeedsOpener() bool {
	return z.l.balance.AnyShared() || z.l.balance.ShutdownLock()
}
func (z lazyLimits) Name(sid string) string { return z.l.balance.Name(sid) }

// Deneme ajanının bilgisayarı: bir standart, bir yönetici hesap (digitalbalance-testengine ile aynı).
const (
	fakeKid   = "S-1-5-21-0-1001"
	fakeAdmin = authz.FakeAdminSID
)

func fakeAccounts() ([]parent.Account, error) {
	return []parent.Account{{SID: fakeKid, Name: `TEST\cocuk`}, {SID: fakeAdmin, Name: `TEST\` + authz.FakeAdmin, Admin: true}}, nil
}

func fakeWindows(account, password string) (string, error) {
	account = strings.TrimPrefix(account, `TEST\`)
	if password == "" || account == "cocuk" && password == authz.FakePassword {
		return "", authz.ErrNotAdmin
	}
	return authz.FakeVerifier{}.VerifyAdmin(account, password)
}

// needAccount: bilgisayarda süre sınırı varsa Yönetici Modu yalnız ekrandaki kişi sınırsız bir
// Windows yöneticisiyse kendi parolasıyla açılır. Sınırsız ikinci bir standart hesap da yetmez.
func (l *limits) needAccount(user string) bool {
	if l.balance == nil || !l.balance.AnyLimits() {
		return false
	}
	if user == "" {
		return true
	}
	sid, err := parent.SIDOf(user)
	return err != nil || l.balance.Limited(sid) || !parent.IsAdmin(sid)
}

// notice: onay penceresinde kimin sınırı olduğu ve hangi yöneticilerin onaylayabileceği yazılır.
func (l *limits) notice(user string) authz.Notice {
	if l.balance == nil || l.accounts == nil {
		return authz.Notice{}
	}
	sid := ""
	if user != "" {
		sid, _ = parent.SIDOf(user)
	}
	list, _ := l.accounts() // okunamazsa yönetici önerilmez
	host, _ := os.Hostname()
	return noticeOf(user, sid, host, l.balance.Accounts(), list, l.allowed)
}

func noticeOf(user, sid, host string, known []digitalbalance.Account, accounts []parent.Account, allowed func(sid string) bool) authz.Notice {
	// Yalnız bu bilgisayarın adı atılır: etki alanı hesabı kısa adıyla açılmaz.
	short := func(name string) string {
		if d, n, ok := strings.Cut(name, `\`); ok && strings.EqualFold(d, host) {
			return n
		}
		return name
	}
	n := authz.Notice{User: short(user), Limited: []string{}, Admins: []string{}}
	var kids []string
	for _, a := range known {
		switch {
		case !a.Limited:
		case a.Kid:
			kids = append(kids, a.Name)
		default:
			n.Limited = append(n.Limited, short(a.Name))
			n.UserLimited = n.UserLimited || a.SID == sid
		}
	}
	if len(n.Limited) == 0 { // sınır henüz bir hesaba bağlanmamış çocuk profilinde
		n.Limited = append(n.Limited, kids...)
	}
	for _, a := range accounts {
		if a.Admin && allowed(a.SID) {
			n.Admins = append(n.Admins, short(a.Name))
		}
	}
	return n
}

// allowed: hesap Yönetici Modu'nu Windows parolasıyla açabilir. Ortak hesabın parolası yetkilinindir;
// ebeveyn parolası konunca yalnız o geçer (ADR-0070).
func (l *limits) allowed(sid string) bool {
	return l.balance == nil || !l.balance.Limited(sid) || l.balance.Shared(sid) && !l.parent.Set()
}

// keyGrant öznenin onay anahtarının geçen kanıtıdır.
func (l *limits) keyGrant(subject string) authz.Grant {
	if l.parent == nil {
		return authz.Grant{}
	}
	return l.parent.KeyGrant(subject)
}

func (l *limits) parentSet() bool { return l.parent != nil && l.parent.Set() }

func (l *limits) checkParent(password string) error {
	if l.parent == nil {
		return authz.ErrNotAdmin
	}
	return l.parent.Check(password)
}
