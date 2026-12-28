package agent

import (
	"context"
	"io"
	"log/slog"
	"net"
	"path/filepath"
	"strings"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/parent"
	"remotecontrol/windows-agent/internal/server"
)

// limits, Dijital dengenin sınırlarını ve ebeveyn parolasını yetki kapısına bağlar; ikisi açılmadan
// önce ve veritabanı açılamazsa kural yoktur.
type limits struct {
	parent  *parent.Service
	balance *digitalbalance.Bridge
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
	l.parent, l.balance = p, digitalbalance.New(bo)
	return nil
}

// lazyLimits: köprü parola hizmetinden sonra kurulur.
type lazyLimits struct{ l *limits }

func (z lazyLimits) Limited(sid string) bool { return z.l.balance.Limited(sid) }
func (z lazyLimits) Shared(sid string) bool  { return z.l.balance.Shared(sid) }
func (z lazyLimits) AnyShared() bool         { return z.l.balance.AnyShared() }
func (z lazyLimits) Name(sid string) string  { return z.l.balance.Name(sid) }

// Deneme ajanının bilgisayarı: bir standart, bir yönetici hesap (digitalbalance-testengine ile aynı).
const (
	fakeKid   = "S-1-5-21-0-1001"
	fakeAdmin = "S-1-5-21-0-1002"
)

func fakeAccounts() ([]parent.Account, error) {
	return []parent.Account{{SID: fakeKid, Name: `TEST\cocuk`}, {SID: fakeAdmin, Name: `TEST\` + authz.FakeAdmin, Admin: true}}, nil
}

func fakeWindows(account, password string) (string, error) {
	account = strings.TrimPrefix(account, `TEST\`)
	if password == "" || account == "cocuk" && password == authz.FakePassword {
		return "", authz.ErrNotAdmin
	}
	return fakeAdmin, authz.FakeVerifier{}.VerifyAdmin(account, password)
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

// allowed: hesap Yönetici Modu'nu Windows parolasıyla açabilir. Ortak hesabın parolası yetkilinindir;
// ebeveyn parolası konunca yalnız o geçer (ADR-0070).
func (l *limits) allowed(sid string) bool {
	return l.balance == nil || !l.balance.Limited(sid) || l.balance.Shared(sid) && !l.parent.Set()
}

func (l *limits) parentSet() bool { return l.parent != nil && l.parent.Set() }

func (l *limits) checkParent(password string) error {
	if l.parent == nil {
		return authz.ErrNotAdmin
	}
	return l.parent.Check(password)
}
