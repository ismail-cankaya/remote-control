package server

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/parent"
	"remotecontrol/windows-agent/internal/protocol"
)

// Dijital denge (ADR-0099, protocol/README.md §5.23); iki kanalda aynıdır. Süreleri ve kuralları ayrı
// kurulan motor saklar ve uygular; burada yetki, parola denetimi ve denetim günlüğü vardır.

const eventBalance = "balance.changed"

func init() {
	for _, p := range []authz.Policy{remotePolicy, localPolicy} {
		p.Add(authz.Paired, "balance.get", "balance.apps", "balance.password", "balance.shutdownLock", "balance.childOn", "balance.week")
		p.Add(authz.Admin, "balance.save", "balance.remove", "balance.skip", "balance.align", "balance.answer", "balance.hours", "balance.exempt", "balance.share", "balance.childOnly", "balance.childOff", "balance.holidays", "balance.kidSave", "balance.kidRemove", "balance.profile", "balance.adopt", "balance.gate", "balance.gateApp", "balance.appAnswer", "balance.category", "balance.homework", "balance.breaks", "balance.taskSave", "balance.taskRemove", "balance.taskAnswer")
	}
	// Ek süreyi yalnız bilgisayarın başındaki ister; kimin istediği ekrandaki hesaptır.
	localPolicy.Add(authz.Paired, "balance.ask", "balance.taskDone")
}

// BalanceService motorun köprüsüdür (digitalbalance.Bridge).
type BalanceService interface {
	Info() digitalbalance.Info
	// Accounts hesapların bilinen son durumudur; motor çalışmazken de yanıt verir.
	Accounts() []digitalbalance.Account
	Call(ctx context.Context, method string, from digitalbalance.From, params json.RawMessage) (json.RawMessage, error)
	// Describe isteğin günlük metnidir.
	Describe(ctx context.Context, method string, params json.RawMessage) string
	// Refresh ve Sync parolanın ve dilin durumunu motora bildirir; Sync bitmesini bekler.
	Refresh()
	Sync(ctx context.Context) error
}

// ClockAlerts, saat değişikliğini ve ek süre isteklerini telefonlara bildirir (alerts.Hub).
type ClockAlerts interface {
	ClockChanged(forward bool)
	SetAsk(id int64, account, name, what string)
	ClearAsk(id int64)
	ParentAlert(what, account string, minutes int)
	LockAlert(clients []string, what, account string)
}

// parentParams, balance.password isteğidir. Password yeni ebeveyn parolasıdır ("" kaldırır);
// Current bugünkü, WindowsPassword Account hesabınınki.
type parentParams struct {
	Password        *string `json:"password"`
	Current         string  `json:"current"`
	Account         string  `json:"account"`
	WindowsPassword string  `json:"windowsPassword"`
	ResetRemote     *bool   `json:"resetRemote"`
}

// setParent ebeveyn parolasını değiştirir. Her deneme günlüğe yazılır; parolalar yazılmaz.
func (s *ControlServer) setParent(by authz.Subject, msg protocol.Message) *rpcError {
	var p parentParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return err
	}
	if p.Password != nil && len(*p.Password) > maxPassword || len(p.Current) > maxPassword || len(p.WindowsPassword) > maxPassword || len(p.Account) > maxAccount {
		return newErr(protocol.CodeInvalidParams, "parola ya da hesap çok uzun")
	}
	m := s.d.Authz
	if m == nil || m.Audit() == nil {
		return elevationErr(authz.ErrAuditUnavailable)
	}
	if s.d.Lock != nil && s.d.Lock.Lock() != nil && p.Password != nil && *p.Password == "" {
		return errLocked("Kilit açıkken ebeveyn parolası kaldırılamaz")
	}
	if _, locked := m.LockedBy(by.ID); locked && p.Current == "" { // Windows parolası kilidi açmaz
		m.Record(by, msg.Method, audit.ResultDenied, "")
		return errLocked("Ayarlar kilitli; bugünkü ebeveyn parolası gerekli")
	}
	was := s.d.Parent.Set()
	reset, err := s.d.Parent.SetParent(by.Key(), parent.Change{New: p.Password, Current: p.Current,
		Account: strings.TrimSpace(p.Account), Password: p.WindowsPassword, ResetRemote: p.ResetRemote,
		Remote: !by.Local, Admin: m.Active(by.ID), Client: clientKey(by)})
	var what []string
	switch {
	case p.Password == nil:
	case *p.Password == "":
		what = append(what, "ebeveyn parolası kaldırıldı")
	case reset:
		what = append(what, "ebeveyn parolası sıfırlandı")
	case was:
		what = append(what, "ebeveyn parolası değişti")
	default:
		what = append(what, "ebeveyn parolası kondu")
	}
	if p.ResetRemote != nil {
		if *p.ResetRemote {
			what = append(what, "sıfırlama yalnız telefondan")
		} else {
			what = append(what, "sıfırlama bilgisayardan da")
		}
	}
	if err != nil {
		m.Record(by, msg.Method, audit.ResultDenied, "")
		return s.parentErr(msg.Method, err)
	}
	m.Record(by, msg.Method, audit.ResultAllowed, strings.Join(what, ", "))
	if reset && s.d.ClockAlerts != nil {
		s.d.ClockAlerts.ParentAlert("reset", "", 0)
	}
	return nil
}

// balanceOwn motora iletilmeyen, burada işlenen isteklerdir; içlerinde parola ya da imza olabilir.
var balanceOwn = methodSet("balance.apps", "balance.password", "balance.shutdownLock", "balance.quick", "balance.quickKey", "balance.quickNonce", "balance.linkInfo", "balance.link", "balance.unlink")

// balanceDetail günlüğe yazılacak hesap ve değişikliktir.
func (s *ControlServer) balanceDetail(msg protocol.Message) string {
	if msg.Method == "balance.link" || msg.Method == "balance.unlink" {
		return s.linkDetail(msg)
	}
	if s.d.Balance == nil || !strings.HasPrefix(msg.Method, "balance.") || balanceOwn[msg.Method] {
		return ""
	}
	params := msg.Params
	if msg.Method == "balance.share" {
		var p shareParams
		if decodeParams(msg.Params, &p) != nil {
			return ""
		}
		params = p.plain()
	}
	return s.d.Balance.Describe(context.Background(), msg.Method, params)
}

// actionName eylemin günlükte görünen adıdır.
func actionName(a string) string {
	switch a {
	case "warn":
		return "uyar"
	case "lock":
		return "kilitle"
	case "dim":
		return "ekranı karart"
	case "sleep":
		return "bilgisayarı uyut"
	}
	return a
}

// shareParams, balance.share isteğidir. Account ve Password karartılan ekranı açacak paroladır; motora
// gitmez.
type shareParams struct {
	SID      string `json:"sid"`
	Shared   *bool  `json:"shared"`
	Account  string `json:"account"`
	Password string `json:"password"`
}

func (p shareParams) plain() json.RawMessage {
	raw, _ := json.Marshal(map[string]any{"sid": p.SID, "shared": p.Shared})
	return raw
}

// share hesap ortak yapılırken parolayı doğrular ve isteğin motora gidecek hâlini verir.
func (s *ControlServer) share(by authz.Subject, msg protocol.Message) (json.RawMessage, *rpcError) {
	var p shareParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	if p.Shared == nil {
		return nil, newErr(protocol.CodeInvalidParams, "shared gerekli")
	}
	if len(p.Password) > maxPassword || len(p.Account) > maxAccount {
		return nil, newErr(protocol.CodeInvalidParams, "parola ya da hesap çok uzun")
	}
	if *p.Shared && !s.accountOf(p.SID).Shared {
		if s.d.Balance.Info().State != digitalbalance.StateReady {
			return nil, balanceErr(digitalbalance.ErrNoEngine)
		}
		if err := s.d.Parent.ProveShare(by.Key(), strings.TrimSpace(p.Account), p.Password); err != nil {
			return nil, s.parentErr(msg.Method, err)
		}
		if err := s.d.Balance.Sync(context.Background()); err != nil { // ekranı açacak hesap önce bilinsin
			return nil, balanceErr(err)
		}
	}
	return p.plain(), nil
}

// shutdownParams, balance.shutdownLock isteğidir. Password ebeveyn parolası, konmamışsa Account Windows
// yöneticisininkidir; motora gitmez.
type shutdownParams struct {
	On       *bool  `json:"on"`
	Account  string `json:"account"`
	Password string `json:"password"`
}

// shutdownLock karartılmış ekranda kapatmanın parola istemesini açar ya da kapatır (ADR-0117).
func (s *ControlServer) shutdownLock(ctx context.Context, by authz.Subject, from digitalbalance.From, msg protocol.Message) (json.RawMessage, *rpcError) {
	var p shutdownParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	if p.On == nil {
		return nil, newErr(protocol.CodeInvalidParams, "on gerekli")
	}
	if len(p.Password) > maxPassword || len(p.Account) > maxAccount {
		return nil, newErr(protocol.CodeInvalidParams, "parola ya da hesap çok uzun")
	}
	m := s.d.Authz
	if m == nil || m.Audit() == nil {
		return nil, elevationErr(authz.ErrAuditUnavailable)
	}
	if s.d.Balance.Info().State != digitalbalance.StateReady {
		return nil, balanceErr(digitalbalance.ErrNoEngine)
	}
	prove, detail := s.d.Parent.Prove, "kapatma şifresi kapatıldı"
	if *p.On { // ekranda bundan sonra bu hesabın parolası sorulur
		prove, detail = s.d.Parent.ProveShare, "kapatma şifresi açıldı"
	}
	if err := prove(by.Key(), strings.TrimSpace(p.Account), p.Password); err != nil {
		m.Record(by, msg.Method, audit.ResultDenied, "")
		return nil, s.parentErr(msg.Method, err)
	}
	if err := s.d.Balance.Sync(ctx); err != nil {
		return nil, balanceErr(err)
	}
	from.Proof = true
	raw, _ := json.Marshal(map[string]any{"on": *p.On})
	out, err := s.d.Balance.Call(ctx, msg.Method, from, raw)
	if err != nil {
		m.Record(by, msg.Method, audit.ResultFailed, "")
		return nil, balanceErr(err)
	}
	m.Record(by, msg.Method, audit.ResultAllowed, detail)
	return out, nil
}

// accountOf hesabın bilinen durumudur; yoksa boş.
func (s *ControlServer) accountOf(sid string) digitalbalance.Account {
	for _, a := range s.d.Balance.Accounts() {
		if a.SID == sid {
			return a
		}
	}
	return digitalbalance.Account{}
}

// balance iki kanalın `balance.*` isteklerini işler. by: değişikliği yapan.
func (s *ControlServer) balance(by authz.Subject, msg protocol.Message) (any, *rpcError) {
	b := s.d.Balance
	if b == nil || s.d.Parent == nil {
		return nil, unavailableReason("Dijital denge bu bilgisayarda kullanılamıyor", "unsupported")
	}
	ctx := context.Background()
	from := digitalbalance.From{Local: by.Local, Admin: s.d.Authz != nil && s.d.Authz.Active(by.ID)}
	params, detail := msg.Params, ""
	switch msg.Method {
	case "balance.apps": // sınır konacak uygulamayı seçmek için; app.list ile aynı biçim
		return s.helperCall(ctx, "app.list", struct{}{})
	case "balance.linkInfo":
		return s.sharedTime(msg)
	case "balance.link", "balance.unlink":
		if _, err := s.sharedTime(msg); err != nil {
			return nil, err
		}
		return s.balanceAfter(ctx, by, from)
	case "balance.quickNonce":
		return map[string]any{"nonce": s.quick.issue(by.ID, time.Now())}, nil
	case "balance.quickKey":
		if err := s.setQuickKey(by, msg, s.d.Authz.SessionGrant(by.ID)); err != nil {
			return nil, err
		}
		return s.balanceAfter(ctx, by, from)
	case "balance.password":
		if err := s.setParent(by, msg); err != nil {
			return nil, err
		}
		return s.balanceAfter(ctx, by, from)
	case "balance.shutdownLock":
		raw, err := s.shutdownLock(ctx, by, from, msg)
		if err != nil {
			return nil, err
		}
		return s.balanceView(by, raw), nil
	case "balance.quick":
		raw, err := s.quickDo(ctx, by, from, msg)
		if err != nil {
			return nil, err
		}
		return s.balanceView(by, raw), nil
	case "balance.share":
		p, err := s.share(by, msg)
		if err != nil {
			return nil, err
		}
		params = p
	}
	if msg.Method == "balance.get" && b.Info().State != digitalbalance.StateReady {
		return s.balanceAfter(ctx, by, from) // sayfada motorun durumu ve ebeveyn parolası görünür
	}
	raw, err := b.Call(ctx, msg.Method, from, params)
	if err != nil {
		return nil, balanceErr(err)
	}
	switch msg.Method {
	case "balance.week":
		return raw, nil
	case "balance.childOn":
		if detail = s.balanceDetail(msg); s.d.Authz != nil && s.d.Authz.Audit() != nil {
			s.d.Authz.Record(by, msg.Method, audit.ResultAllowed, detail)
		}
	case "balance.save", "balance.hours", "balance.gate", "balance.gateApp", "balance.appAnswer", "balance.homework", "balance.breaks", "balance.profile", "balance.adopt":
		if s.d.Authz != nil { // sınır kondu: yönetici olduğu gösterilmeden açılanlar kapanır
			s.d.Authz.EndUnproven(by.ID)
		}
	}
	return s.balanceView(by, raw), nil
}

// balanceAfter parola ya da onay anahtarı değişince güncel durumdur. İkisi motor kurulu olmadan da
// değişir; o zaman hesaplar boştur ve engine motorun durumudur.
func (s *ControlServer) balanceAfter(ctx context.Context, by authz.Subject, from digitalbalance.From) (any, *rpcError) {
	raw, err := s.d.Balance.Call(ctx, "balance.get", from, nil)
	if err != nil {
		state := s.d.Balance.Info().State
		if state == digitalbalance.StateReady { // bağlantı bu arada koptu
			state = digitalbalance.StateStopped
		}
		limits := slices.ContainsFunc(s.d.Balance.Accounts(), func(a digitalbalance.Account) bool { return a.Limited })
		raw, _ = json.Marshal(map[string]any{
			"accounts": []any{}, "engine": map[string]any{"state": state, "limits": limits},
		})
	}
	return s.balanceView(by, raw), nil
}

// balanceView motorun yanıtına ebeveyn parolasının ve kumandanın onay anahtarının durumunu ekler.
func (s *ControlServer) balanceView(by authz.Subject, raw json.RawMessage) any {
	out := map[string]any{}
	var state map[string]json.RawMessage
	if err := json.Unmarshal(raw, &state); err != nil {
		s.d.Log.Error("Dijital denge yanıtı çözülemedi", "err", err)
	}
	for k, v := range state {
		out[k] = v
	}
	st := s.d.Parent.State()
	p := map[string]any{"set": st.Set, "resetRemote": st.ResetRemote}
	if st.Account != "" {
		p["account"] = st.Account
	}
	out["parent"] = p
	if s.sharing() {
		out["links"] = s.linksJSON()
	}
	if !by.Local {
		out["quick"] = map[string]any{"key": s.d.Parent.KeyProves(by.ID)}
	}
	return out
}

// parentErr parola işlemlerinin hatalarını protokole eşler.
func (s *ControlServer) parentErr(method string, err error) *rpcError {
	if e := elevationErr(err); e != nil {
		return e
	}
	switch {
	case errors.Is(err, parent.ErrResetRemote):
		return unavailableReason("Ebeveyn parolası yalnız eşleşmiş telefondan sıfırlanabilir", "reset_remote")
	case errors.Is(err, parent.ErrNoPhone):
		return unavailableReason("Önce bir telefon eşleştirin", "no_phone")
	case errors.Is(err, parent.ErrInvalid):
		return newErr(protocol.CodeInvalidParams, "password 4-128 karakter olmalı")
	}
	s.d.Log.Error("parola işlemi yapılamadı", "method", method, "err", err)
	return newErr(protocol.CodeInternal, "Süre sınırı işlemi yapılamadı")
}

// balanceErr motorun hatasını protokole çevirir; kodlar ve nedenler aynıdır.
func balanceErr(err error) *rpcError {
	var e *digitalbalance.Error
	update := unavailableReason("Dijital denge ile uygulamanın sürümleri uyuşmuyor", "update_required")
	switch {
	case errors.Is(err, digitalbalance.ErrUpdate):
		return update
	case !errors.As(err, &e):
		return unavailableReason("Dijital denge bu bilgisayarda çalışmıyor", "balance_stopped")
	case e.Code == "update_required", e.Code == protocol.CodeUnknownMethod:
		return update
	case e.Data["reason"] == reasonAdminRequired:
		return elevationErr(authz.ErrAdminRequired)
	}
	out := &rpcError{code: e.Code, message: e.Message}
	if len(e.Data) > 0 {
		out.data = e.Data
	}
	return out
}

// BalanceChanged değişikliği iki kanala duyurur; alan taraf balance.get ile okur.
func (s *ControlServer) BalanceChanged() {
	s.guardRefresh() // ekrandaki kişi değişmiş olabilir
	if s.d.Lock != nil {
		s.d.Lock.Refresh() // hesap verildiyse kilit başlar, geri alındıysa biter
	}
	s.reg.each(func(c *conn) { go c.sendEvent(eventBalance, struct{}{}) })
	if s.localEvent != nil {
		s.localEvent(eventBalance, struct{}{})
	}
}

// BalanceState motor kurulunca, durunca ya da kaldırılınca sayfaları ve yetenekleri tazeler.
func (s *ControlServer) BalanceState() {
	s.capabilitiesDirty()
	s.BalanceChanged()
}

// VerifyScreen karartılan ekranda yazılan parolayı motor için doğrular (digitalbalance.Options.Verify).
func VerifyScreen(p *parent.Service) func(key, password string) *digitalbalance.Error {
	return func(key, password string) *digitalbalance.Error {
		err := p.VerifyScreen(key, password)
		if err == nil {
			return nil
		}
		e := elevationErr(err)
		if e == nil {
			return &digitalbalance.Error{Code: protocol.CodeInternal, Message: "Parola doğrulanamadı"}
		}
		out := &digitalbalance.Error{Code: e.code, Message: e.message}
		if raw, err := json.Marshal(e.data); err == nil {
			_ = json.Unmarshal(raw, &out.Data)
		}
		return out
	}
}

// shortName hesabın bilgisayar adı olmadan yazımıdır.
func shortName(account string) string { return account[strings.LastIndexByte(account, '\\')+1:] }

// choiceName karartma ekranındaki seçimin günlükteki adıdır.
func choiceName(c string) string {
	switch c {
	case "30", "60":
		return c + " dk açıldı"
	case "free":
		return "bugün serbest"
	case "parent":
		return "ebeveyn kullanıyor"
	}
	return c
}

// BalanceEvent sayacın olaylarını günlüğe yazar; saat değişikliğini telefonlara da bildirir.
func (s *ControlServer) BalanceEvent(e digitalbalance.Event) {
	by := authz.Subject{ID: "system", Name: "Bilgisayar"}
	record := func(action, detail string) {
		if m := s.d.Authz; m != nil && m.Audit() != nil {
			m.Record(by, action, audit.ResultAllowed, detail)
		}
	}
	switch e.Kind {
	case digitalbalance.EventReached:
		who := e.Account
		if e.App != "" {
			who += ", " + e.App
		}
		if e.Hours {
			who += ", kullanım saati"
		}
		record("balance.reached", who+", "+actionName(e.Action))
	case digitalbalance.EventAsk:
		if !e.Again {
			who := e.Account
			if e.App != "" {
				who += ", " + e.App
			}
			if e.Hours {
				who += ", kullanım saati"
			}
			if e.NewApp {
				who += ", uygulama izni"
			}
			if e.Task != "" {
				who += ", görev: " + e.Task
			}
			record("balance.ask", who)
		}
		if s.d.ClockAlerts != nil {
			switch {
			case e.Task != "":
				s.d.ClockAlerts.SetAsk(e.Ask, shortName(e.Account), e.Task, "task")
			case e.NewApp:
				s.d.ClockAlerts.SetAsk(e.Ask, shortName(e.Account), e.App, "app")
			default:
				s.d.ClockAlerts.SetAsk(e.Ask, shortName(e.Account), e.App, "")
			}
		}
	case digitalbalance.EventAskDone:
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ClearAsk(e.Ask)
		}
	case digitalbalance.EventUnlock:
		record("balance.unlock", e.Account+", "+choiceName(e.Action))
	case digitalbalance.EventPower:
		what := "parolayla kapatıldı"
		if e.Action == "switch" {
			what = "parolayla hesap değiştirildi"
		}
		record("balance.power", e.Account+", "+what)
	case digitalbalance.EventChildOn:
		// Ebeveynin bilgisayarda açık bıraktığı yetki çocuğa geçmesin.
		if m := s.d.Authz; m != nil {
			m.EndLocal()
		}
	case digitalbalance.EventBadPassword:
		if m := s.d.Authz; m != nil && m.Audit() != nil {
			m.Record(by, "balance.unlock", audit.ResultDenied, e.Account+", parola yanlış")
		}
	case digitalbalance.EventShadeClosed:
		record("balance.shadeClosed", e.Account)
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ParentAlert("closed", shortName(e.Account), 0)
		}
	case digitalbalance.EventOff:
		m := int(e.OffMs / time.Minute.Milliseconds())
		record("balance.off", fmt.Sprintf("%d dk", m))
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ParentAlert("off", "", m)
		}
	case digitalbalance.EventNewAccount:
		record("balance.newAccount", e.Account)
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ParentAlert("account", shortName(e.Account), 0)
		}
	case digitalbalance.EventClock:
		dir, jump := "ileri", time.Duration(e.JumpMs)*time.Millisecond
		if jump < 0 {
			dir = "geri"
		}
		record("balance.clock", fmt.Sprintf("%d dk %s", int(jump.Abs().Round(time.Minute)/time.Minute), dir))
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ClockChanged(jump > 0)
		}
	}
}
