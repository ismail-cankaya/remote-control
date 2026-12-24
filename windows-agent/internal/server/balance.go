package server

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/balance"
	"remotecontrol/windows-agent/internal/protocol"
)

// Dijital denge (ADR-0068, protocol/README.md §5.23); iki kanalda aynıdır.

const eventBalance = "balance.changed"

func init() {
	for _, p := range []authz.Policy{remotePolicy, localPolicy} {
		p.Add(authz.Paired, "balance.get", "balance.apps", "balance.password", "balance.childOn", "balance.week")
		p.Add(authz.Admin, "balance.save", "balance.remove", "balance.skip", "balance.align", "balance.answer", "balance.hours", "balance.exempt", "balance.share", "balance.childOnly", "balance.childOff", "balance.holidays", "balance.kidSave", "balance.kidRemove", "balance.profile", "balance.gate", "balance.gateApp", "balance.appAnswer", "balance.category", "balance.homework", "balance.breaks", "balance.taskSave", "balance.taskRemove", "balance.taskAnswer")
	}
	// Ek süreyi yalnız bilgisayarın başındaki ister; kimin istediği ekrandaki hesaptır.
	localPolicy.Add(authz.Paired, "balance.ask", "balance.taskDone")
}

// BalanceService, süre sayacı ve sınırlarıdır (balance.Engine).
type BalanceService interface {
	State() ([]balance.AccountState, error)
	SaveLimit(ctx context.Context, sid, app string, minutes int, action string, days balance.LimitDays) error
	SaveHours(sid string, windows []balance.Window, action string) error
	SetExempt(ctx context.Context, sid, app string, on bool) error
	Remove(sid string, id int64) error
	Skip(sid string, id int64, on bool) error
	Align(sid string) error
	Ask(sid string, rule int64) error
	Answer(sid string, rule, ask int64, minutes int) error
	Share(key, sid string, on bool, account, password string) error
	SetParent(key string, c balance.ParentChange) (reset bool, err error)
	Parent() balance.ParentState
	Holidays() []balance.Holiday
	SetHolidays([]balance.Holiday) error
	SetChildOnly(sid string, on bool) error
	SetChild(sid string, on bool, kid string, admin bool) error
	SaveKid(sid, name, age string) (string, error)
	RemoveKid(sid string) error
	SetProfile(sid, kid string) error
	Doors() ([]balance.Door, error)
	SetGate(ctx context.Context, sid, mode string) error
	SetCategory(ctx context.Context, app, category string) error
	Categorized() []balance.Categorized
	SaveTask(sid string, t balance.Task) error
	RemoveTask(sid string, id int64) error
	FinishTask(id int64) error
	AnswerTask(sid string, id int64, allow bool) error
	SetBreaks(sid string, b balance.Breaks) error
	Week(sid string, back int) (balance.Week, error)
	SetHomework(sid string, windows []balance.Window) error
	SkipHomework(sid string, on bool) error
	AnswerApp(sid string, ask int64, allow bool) error
	SetAppRule(ctx context.Context, sid, app, rule string) error
	Pause(sid string, on bool) error
	Give(sid string, rule int64, minutes int) error
	Prove(key, account, password string) error
	QuickKey(client string) ([]byte, error)
	SetQuickKey(client string, key []byte) error
}

// ClockAlerts, saat değişikliğini ve ek süre isteklerini telefonlara bildirir (alerts.Hub).
type ClockAlerts interface {
	ClockChanged(forward bool)
	SetAsk(id int64, account, name, what string)
	ClearAsk(id int64)
	ParentAlert(what, account string, minutes int)
}

// holiday, first ile last arasındaki tatildir (ikisi dahil, "2026-01-26").
type holiday struct {
	First string `json:"first"`
	Last  string `json:"last"`
}

type balanceParams struct {
	Daily    bool            `json:"daily"`    // balance.taskSave
	Breaks   *balance.Breaks `json:"breaks"`   // balance.breaks
	Back     int             `json:"back"`     // balance.week
	Category *string         `json:"category"` // balance.category
	Allow    *bool           `json:"allow"`    // balance.appAnswer
	Mode     string          `json:"mode"`     // balance.gate
	Rule     *string         `json:"rule"`     // balance.gateApp
	SID      string          `json:"sid"`
	ID       int64           `json:"id"`
	App      string          `json:"app"` // boş: bilgisayarın tamamı
	Minutes  int             `json:"minutes"`
	Action   string          `json:"action"`
	Skip     *bool           `json:"skip"`
	Request  int64           `json:"request"`
	// OffDays: sınırın uygulanmadığı günler; gelmezse değişmez.
	OffDays *[]int `json:"offDays"`
	// DayMinutes: günlerin kendi süresi, pazartesiden; 0: minutes geçer. Gelmezse değişmez.
	DayMinutes *[]int       `json:"dayMinutes"`
	Holidays   *[]holiday   `json:"holidays"`
	Windows    []hourWindow `json:"windows"`
	Exempt     *bool        `json:"exempt"`
	Shared     *bool        `json:"shared"`
	On         *bool        `json:"on"` // balance.childOnly
	// Name ve Age balance.kidSave'in, Profile balance.profile ve balance.childOn'un.
	Name    string `json:"name"`
	Age     string `json:"age"`
	Profile string `json:"profile"`
	// Account ve Password balance.share'in kanıtıdır.
	Account  string `json:"account"`
	Password string `json:"password"`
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
	was := s.d.Balance.Parent().Set
	reset, err := s.d.Balance.SetParent(by.Key(), balance.ParentChange{New: p.Password, Current: p.Current,
		Account: strings.TrimSpace(p.Account), Password: p.WindowsPassword, ResetRemote: p.ResetRemote,
		Remote: !by.Local, Admin: m.Active(by.ID)})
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
		return s.balanceErr(msg.Method, err)
	}
	m.Record(by, msg.Method, audit.ResultAllowed, strings.Join(what, ", "))
	if reset && s.d.ClockAlerts != nil {
		s.d.ClockAlerts.ParentAlert("reset", "", 0)
	}
	return nil
}

// hourWindow bir kullanım saatidir; days 1 (pazartesi) – 7, saatler "HH:MM".
type hourWindow struct {
	Days []int  `json:"days"`
	From string `json:"from"`
	To   string `json:"to"`
}

func clockText(m int) string { return fmt.Sprintf("%02d:%02d", m/60, m%60) }

// windowsOf istekteki saatleri çevirir; geçersizse nil.
func windowsOf(list []hourWindow) []balance.Window {
	out := make([]balance.Window, 0, len(list))
	for _, w := range list {
		days, ok := balance.DaysOf(w.Days)
		from, err1 := time.Parse("15:04", w.From)
		to, err2 := time.Parse("15:04", w.To)
		if !ok || err1 != nil || err2 != nil {
			return nil
		}
		out = append(out, balance.Window{Days: days, From: from.Hour()*60 + from.Minute(), To: to.Hour()*60 + to.Minute()})
	}
	return out
}

func windowsJSON(ws []balance.Window) []hourWindow {
	list := []hourWindow{}
	for _, w := range ws {
		list = append(list, hourWindow{w.Days.List(), clockText(w.From), clockText(w.To)})
	}
	return list
}

// hoursDetail saatlerin günlükteki yazımıdır: "1-2-3 09:00-21:00".
func hoursDetail(list []hourWindow) string {
	var out []string
	for i, w := range list {
		if i == 5 {
			out = append(out, "…")
			break
		}
		days := strings.Trim(strings.ReplaceAll(fmt.Sprint(w.Days), " ", "-"), "[]")
		out = append(out, fmt.Sprintf("%.20s %.5s-%.5s", days, w.From, w.To))
	}
	return strings.Join(out, ", ")
}

func conflictReason(msg, reason string) *rpcError {
	return &rpcError{code: protocol.CodeConflict, message: msg, data: map[string]string{"reason": reason}}
}

// balanceDetail günlüğe yazılacak hesap ve değişikliktir.
func (s *ControlServer) balanceDetail(msg protocol.Message) string {
	var p balanceParams
	if s.d.Balance == nil || !strings.HasPrefix(msg.Method, "balance.") || decodeParams(msg.Params, &p) != nil {
		return ""
	}
	if msg.Method == "balance.holidays" && p.Holidays != nil {
		var out []string
		for i, h := range *p.Holidays {
			if i == 5 {
				out = append(out, "…")
				break
			}
			out = append(out, fmt.Sprintf("%.10s – %.10s", h.First, h.Last))
		}
		return strings.Join(out, ", ")
	}
	if msg.Method == "balance.category" && p.Category != nil {
		name := fmt.Sprintf("%.80s", p.App)
		for _, x := range s.d.Balance.Categorized() {
			if x.Keys[0] == p.App {
				name = x.Name
			}
		}
		return name + ": " + categoryText(*p.Category)
	}
	if msg.Method == "balance.kidSave" && p.SID == "" {
		return fmt.Sprintf("%.40s, yaş %.5s", p.Name, cmp.Or(p.Age, "yok"))
	}
	list, err := s.d.Balance.State()
	if err != nil {
		return ""
	}
	for _, a := range list {
		if a.SID != p.SID && !(p.SID == "" && a.Current && msg.Method == "balance.childOn") {
			continue
		}
		who := a.Name
		if app := appName(a, p); app != "" {
			who += ", " + app
		}
		if a.Hours != nil && p.ID != 0 && a.Hours.ID == p.ID {
			who += ", kullanım saati"
		}
		switch msg.Method {
		case "balance.hours":
			return fmt.Sprintf("%s: kullanım saati %s, %s", who, hoursDetail(p.Windows), actionName(p.Action))
		case "balance.taskSave":
			return fmt.Sprintf("%s: görev %.60s, %d dk", a.Name, p.Name, p.Minutes)
		case "balance.taskRemove", "balance.taskAnswer":
			for _, t := range a.Tasks {
				if t.ID == p.ID {
					who += ", " + t.Name
				}
			}
			switch {
			case p.Allow == nil:
				return who + ": görev silindi"
			case *p.Allow:
				return who + ": görev onaylandı"
			}
			return who + ": görev onaylanmadı"
		case "balance.breaks":
			if p.Breaks == nil {
				return who
			}
			s := who + ": mola yok"
			if p.Breaks.Every > 0 {
				s = fmt.Sprintf("%s: %d dakikada bir %d dk mola", who, p.Breaks.Every, p.Breaks.Length)
				if p.Breaks.Force {
					s += ", zorunlu"
				}
			}
			if p.Breaks.Eyes {
				s += ", göz dinlendirme"
			}
			return s
		case "balance.homework":
			switch {
			case p.Skip != nil && *p.Skip:
				return who + ": ödev saati bugün uygulanmaz"
			case p.Skip != nil:
				return who + ": ödev saati bugün yeniden uygulanır"
			case len(p.Windows) == 0:
				return who + ": ödev saati kaldırıldı"
			}
			return who + ": ödev saati " + hoursDetail(p.Windows)
		case "balance.exempt":
			if p.Exempt != nil && !*p.Exempt {
				return who + ": yeniden sayılır"
			}
			return who + ": sınıra sayılmaz"
		case "balance.save":
			s := fmt.Sprintf("%s: %d dk, %s", who, p.Minutes, actionName(p.Action))
			if p.OffDays != nil && len(*p.OffDays) > 0 {
				s += fmt.Sprintf(", uygulanmayan gün %.20s", strings.Trim(strings.ReplaceAll(fmt.Sprint(*p.OffDays), " ", "-"), "[]"))
			}
			if p.DayMinutes != nil && slices.ContainsFunc(*p.DayMinutes, func(m int) bool { return m > 0 }) {
				s += fmt.Sprintf(", günlere göre %.60s", strings.Trim(strings.ReplaceAll(fmt.Sprint(*p.DayMinutes), " ", "-"), "[]"))
			}
			return s
		case "balance.share":
			if p.Shared != nil && !*p.Shared {
				return who + ": ortak hesap değil"
			}
			return who + ": ortak hesap"
		case "balance.childOnly":
			if p.On != nil && !*p.On {
				return who + ": süre hep sayılır"
			}
			return who + ": süre yalnız çocuk kullanırken sayılır"
		case "balance.childOn":
			if kid := kidName(list, cmp.Or(p.Profile, a.Profile)); kid != "" {
				return who + ": " + kid + " kullanıyor"
			}
			return who + ": çocuk kullanıyor"
		case "balance.kidSave":
			return fmt.Sprintf("%s: %.40s, yaş %.5s", who, p.Name, cmp.Or(p.Age, "yok"))
		case "balance.kidRemove":
			return who + ": profil silindi"
		case "balance.profile":
			if kid := kidName(list, p.Profile); kid != "" {
				return who + ": " + kid + " profili"
			}
			return who + ": profilsiz"
		case "balance.gate":
			switch p.Mode {
			case balance.GateAllow:
				return who + ": yalnız izinli uygulamalar açılır"
			case balance.GateApprove:
				return who + ": yeni uygulama izin ister"
			}
			return who + ": engellenmeyen uygulamalar açılır"
		case "balance.appAnswer":
			for _, q := range a.Wants {
				if q.ID == p.Request {
					who += ", " + q.Name
				}
			}
			if p.Allow != nil && *p.Allow {
				return who + ": izin verildi"
			}
			return who + ": izin verilmedi"
		case "balance.gateApp":
			switch rule := p.Rule; {
			case rule == nil:
			case *rule == balance.AppAllowed:
				return who + ": izinli"
			case *rule == balance.AppBlocked:
				return who + ": engelli"
			default:
				return who + ": listeden çıkarıldı"
			}
		case "balance.childOff":
			return who + ": ebeveyn kullanıyor"
		case "balance.answer":
			if p.Minutes == 0 {
				return who + ": ek süre reddedildi"
			}
			return fmt.Sprintf("%s: %d dk ek süre", who, p.Minutes)
		case "balance.skip":
			if p.Skip != nil && !*p.Skip {
				return who + ": yeniden uygula"
			}
			return who + ": bugün uygulama"
		}
		return who
	}
	return ""
}

func kidName(list []balance.AccountState, sid string) string {
	for _, a := range list {
		if a.Kid && a.SID == sid {
			return a.Name
		}
	}
	return ""
}

// appName isteğin uygulamasıdır; bilgisayarın tamamıysa "".
func appName(a balance.AccountState, p balanceParams) string {
	for _, r := range a.Rules {
		if len(r.App.Keys) > 0 && (r.ID == p.ID || r.App.Keys[0] == p.App) {
			return r.App.Name
		}
	}
	for _, x := range a.Exempt {
		if x.Keys[0] == p.App {
			return x.Name
		}
	}
	for _, x := range a.Gated {
		if x.Keys[0] == p.App {
			return x.Name
		}
	}
	for _, u := range a.Apps {
		if u.ID == p.App {
			return u.Name
		}
	}
	return p.App
}

// actionName eylemin günlükte görünen adıdır.
func actionName(a string) string {
	switch a {
	case balance.ActionWarn:
		return "uyar"
	case balance.ActionLock:
		return "kilitle"
	case balance.ActionDim:
		return "ekranı karart"
	case balance.ActionSleep:
		return "bilgisayarı uyut"
	}
	return a
}

// balance iki kanalın `balance.*` isteklerini işler. by: değişikliği yapan.
func (s *ControlServer) balance(by authz.Subject, msg protocol.Message) (any, *rpcError) {
	b := s.d.Balance
	if b == nil {
		return nil, unavailableReason("Dijital denge bu bilgisayarda kullanılamıyor", "unsupported")
	}
	var p balanceParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	var err error
	switch msg.Method {
	case "balance.get":
	case "balance.apps": // sınır konacak uygulamayı seçmek için; app.list ile aynı biçim
		return s.helperCall(context.Background(), "app.list", struct{}{})
	case "balance.save":
		var days balance.LimitDays
		if p.OffDays != nil {
			d, ok := balance.DaysOf(*p.OffDays)
			if !ok {
				return nil, newErr(protocol.CodeInvalidParams, "offDays 1-7 arası günler olmalı")
			}
			days.Off = &d
		}
		if p.DayMinutes != nil {
			if len(*p.DayMinutes) != 7 {
				return nil, newErr(protocol.CodeInvalidParams, "dayMinutes 7 sayı olmalı")
			}
			days.Minutes = (*balance.DayMinutes)(*p.DayMinutes)
		}
		err = b.SaveLimit(context.Background(), p.SID, p.App, p.Minutes, p.Action, days)
	case "balance.hours":
		err = b.SaveHours(p.SID, windowsOf(p.Windows), p.Action)
	case "balance.exempt":
		if p.Exempt == nil {
			return nil, newErr(protocol.CodeInvalidParams, "exempt gerekli")
		}
		err = b.SetExempt(context.Background(), p.SID, p.App, *p.Exempt)
	case "balance.share":
		if p.Shared == nil {
			return nil, newErr(protocol.CodeInvalidParams, "shared gerekli")
		}
		if len(p.Password) > maxPassword || len(p.Account) > maxAccount {
			return nil, newErr(protocol.CodeInvalidParams, "parola ya da hesap çok uzun")
		}
		err = b.Share(by.Key(), p.SID, *p.Shared, strings.TrimSpace(p.Account), p.Password)
	case "balance.holidays":
		if p.Holidays == nil {
			return nil, newErr(protocol.CodeInvalidParams, "holidays gerekli")
		}
		list := []balance.Holiday{}
		for _, h := range *p.Holidays {
			list = append(list, balance.Holiday(h))
		}
		err = b.SetHolidays(list)
	case "balance.childOnly":
		if p.On == nil {
			return nil, newErr(protocol.CodeInvalidParams, "on gerekli")
		}
		err = b.SetChildOnly(p.SID, *p.On)
	case "balance.childOn": // sid boşsa ekrandaki hesap
		if err = b.SetChild(p.SID, true, p.Profile, s.d.Authz != nil && s.d.Authz.Active(by.ID)); err == nil && s.d.Authz != nil && s.d.Authz.Audit() != nil {
			s.d.Authz.Record(by, msg.Method, audit.ResultAllowed, s.balanceDetail(msg))
		}
	case "balance.childOff":
		err = b.SetChild(p.SID, false, "", true)
	case "balance.kidSave":
		_, err = b.SaveKid(p.SID, p.Name, p.Age)
	case "balance.kidRemove":
		err = b.RemoveKid(p.SID)
	case "balance.profile":
		err = b.SetProfile(p.SID, p.Profile)
	case "balance.quickNonce":
		return map[string]any{"nonce": s.quick.issue(by.ID, time.Now())}, nil
	case "balance.quickKey":
		if err := s.setQuickKey(by, msg); err != nil {
			return nil, err
		}
	case "balance.quick":
		if err := s.quickDo(by, msg); err != nil {
			return nil, err
		}
	case "balance.gate":
		err = b.SetGate(context.Background(), p.SID, p.Mode)
	case "balance.taskSave":
		err = b.SaveTask(p.SID, balance.Task{ID: p.ID, Name: p.Name, Minutes: p.Minutes, Daily: p.Daily, App: p.App})
	case "balance.taskRemove":
		err = b.RemoveTask(p.SID, p.ID)
	case "balance.taskDone":
		err = b.FinishTask(p.ID)
	case "balance.taskAnswer":
		if p.Allow == nil {
			return nil, newErr(protocol.CodeInvalidParams, "allow gerekli")
		}
		err = b.AnswerTask(p.SID, p.ID, *p.Allow)
	case "balance.breaks":
		if p.Breaks == nil {
			return nil, newErr(protocol.CodeInvalidParams, "breaks gerekli")
		}
		err = b.SetBreaks(p.SID, *p.Breaks)
	case "balance.week":
		return s.balanceWeek(by, p)
	case "balance.homework":
		switch {
		case p.Skip != nil:
			err = b.SkipHomework(p.SID, *p.Skip)
		case p.Windows == nil:
			return nil, newErr(protocol.CodeInvalidParams, "windows ya da skip gerekli")
		default:
			err = b.SetHomework(p.SID, windowsOf(p.Windows))
		}
	case "balance.category":
		if p.Category == nil {
			return nil, newErr(protocol.CodeInvalidParams, "category gerekli")
		}
		err = b.SetCategory(context.Background(), p.App, *p.Category)
	case "balance.appAnswer":
		if p.Allow == nil {
			return nil, newErr(protocol.CodeInvalidParams, "allow gerekli")
		}
		err = b.AnswerApp(p.SID, p.Request, *p.Allow)
	case "balance.gateApp":
		if p.Rule == nil {
			return nil, newErr(protocol.CodeInvalidParams, "rule gerekli")
		}
		err = b.SetAppRule(context.Background(), p.SID, p.App, *p.Rule)
	case "balance.password":
		if e := s.setParent(by, msg); e != nil {
			return nil, e
		}
	case "balance.remove":
		err = b.Remove(p.SID, p.ID)
	case "balance.skip":
		if p.Skip == nil {
			return nil, newErr(protocol.CodeInvalidParams, "skip gerekli")
		}
		err = b.Skip(p.SID, p.ID, *p.Skip)
	case "balance.align":
		err = b.Align(p.SID)
	case "balance.ask":
		err = b.Ask("", p.ID)
	case "balance.answer":
		err = b.Answer(p.SID, p.ID, p.Request, p.Minutes)
	default:
		return nil, unknownMethod(msg.Method)
	}
	if err != nil {
		return nil, s.balanceErr(msg.Method, err)
	}
	switch msg.Method {
	case "balance.save", "balance.hours", "balance.gate", "balance.gateApp", "balance.appAnswer", "balance.homework", "balance.breaks", "balance.profile":
		if s.d.Authz != nil { // sınır kondu: yönetici olduğu gösterilmeden açılanlar kapanır
			s.d.Authz.EndUnproven(by.ID)
		}
	}
	list, err := b.State()
	if err != nil {
		s.d.Log.Error("kullanım okunamadı", "err", err)
		return nil, newErr(protocol.CodeInternal, "Kullanım okunamadı")
	}
	out := balanceJSON(list, b.Parent())
	if by.Local && (s.d.Authz == nil || !s.d.Authz.Active(by.ID)) {
		hideOthers(out, list)
	} else if doors, err := b.Doors(); err != nil {
		s.d.Log.Warn("açık kapılar okunamadı", "err", err)
	} else {
		l := []map[string]string{}
		for _, d := range doors {
			x := map[string]string{"kind": d.Kind}
			if d.Account != "" {
				x["account"] = shortName(d.Account)
			}
			l = append(l, x)
		}
		out["doors"] = l
	}
	if !by.Local {
		key, err := b.QuickKey(by.ID)
		if err != nil {
			s.d.Log.Warn("onay anahtarı okunamadı", "err", err)
		}
		out["quick"] = map[string]any{"key": key != nil}
	}
	categories := []map[string]any{}
	for _, x := range b.Categorized() {
		categories = append(categories, map[string]any{"id": x.Keys[0], "name": x.Name, "category": x.Category})
	}
	out["categories"], out["week"] = categories, true
	holidays := []holiday{}
	for _, h := range b.Holidays() {
		holidays = append(holidays, holiday(h))
	}
	out["holidays"] = holidays
	return out, nil
}

// balanceWeek haftalık özeti döner. Bilgisayarın başındaki, Yönetici Modu kapalıyken yalnız kendi
// süresinin işlediği hesabı görür (ADR-0074).
func (s *ControlServer) balanceWeek(by authz.Subject, p balanceParams) (any, *rpcError) {
	if by.Local && (s.d.Authz == nil || !s.d.Authz.Active(by.ID)) {
		list, err := s.d.Balance.State()
		if err != nil {
			return nil, s.balanceErr("balance.week", err)
		}
		if !slices.ContainsFunc(list, func(a balance.AccountState) bool { return a.SID == p.SID && a.Own }) {
			return nil, elevationErr(authz.ErrAdminRequired)
		}
	}
	w, err := s.d.Balance.Week(p.SID, p.Back)
	if err != nil {
		return nil, s.balanceErr("balance.week", err)
	}
	days := []map[string]any{}
	for _, d := range w.Days {
		x := map[string]any{"day": d.Day, "usedSeconds": int(d.Used / time.Second)}
		if d.Extra > 0 {
			x["extraSeconds"] = int(d.Extra / time.Second)
		}
		if d.Off > 0 {
			x["offSeconds"] = int(d.Off / time.Second)
		}
		days = append(days, x)
	}
	categories := map[string]int{}
	for c, d := range w.Categories {
		categories[c] = int(d / time.Second)
	}
	return map[string]any{"sid": p.SID, "back": p.Back, "weeksBack": balance.MaxWeeksBack, "days": days, "apps": usesJSON(w.Apps),
		"categories": categories, "previousSeconds": int(w.Previous / time.Second)}, nil
}

func usesJSON(list []balance.AppUse) []map[string]any {
	out := make([]map[string]any, 0, len(list))
	for _, u := range list {
		x := map[string]any{"id": u.ID, "name": u.Name, "usedSeconds": int(u.Used / time.Second)}
		if u.Category != "" {
			x["category"] = u.Category
		}
		out = append(out, x)
	}
	return out
}

func categoryText(c string) string {
	switch c {
	case balance.CategoryGame:
		return "oyun"
	case balance.CategoryVideo:
		return "video"
	case balance.CategoryChat:
		return "sohbet"
	case balance.CategoryStudy:
		return "ders"
	case balance.CategoryNone:
		return "kategorisiz"
	}
	return "kendiliğinden"
}

// hideOthers, bilgisayarın ekranındaki kişiye başkasının kullanımını ve kurallarını göstermez
// (ADR-0074); kalan, hesabın ne olduğu ve sınırı olup olmadığıdır.
func hideOthers(out map[string]any, list []balance.AccountState) {
	accounts := out["accounts"].([]map[string]any)
	for i, a := range list {
		if a.Own {
			continue
		}
		x := map[string]any{"private": true, "limited": a.Limited}
		for _, k := range []string{"sid", "name", "admin", "current", "kid", "profile", "shared", "child"} {
			if v, ok := accounts[i][k]; ok {
				x[k] = v
			}
		}
		accounts[i] = x
	}
}

// balanceErr sayacın hatalarını protokole eşler.
func (s *ControlServer) balanceErr(method string, err error) *rpcError {
	if e := elevationErr(err); e != nil {
		return e
	}
	switch {
	case errors.Is(err, balance.ErrInvalid) && strings.HasPrefix(method, "balance.child"),
		errors.Is(err, balance.ErrUnknown) && method == "balance.childOn":
		return unavailableReason("Bu hesapta süre yalnız çocuk kullanırken sayılacak şekilde ayarlanmamış", "no_child_mode")
	case errors.Is(err, balance.ErrSharedAction):
		return conflictReason("Ortak hesapta süre dolunca yalnız uyarılır ya da ekran karartılır", "shared_action")
	case errors.Is(err, balance.ErrResetRemote):
		return unavailableReason("Ebeveyn parolası yalnız eşleşmiş telefondan sıfırlanabilir", "reset_remote")
	case errors.Is(err, balance.ErrNoPhone):
		return unavailableReason("Önce bir telefon eşleştirin", "no_phone")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.password":
		return newErr(protocol.CodeInvalidParams, "password 4-128 karakter olmalı")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.answer":
		return newErr(protocol.CodeInvalidParams, "minutes 0, 15, 30 ya da 60 olmalı")
	case errors.Is(err, balance.ErrName):
		return conflictReason("Bu adda başka bir çocuk var", "name_taken")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.kidSave":
		return newErr(protocol.CodeInvalidParams, "name 1-40 karakter, age 2-4, 5-7, 8-12 ya da 13-17 olmalı")
	case errors.Is(err, balance.ErrTooMany) && method == "balance.kidSave":
		return newErr(protocol.CodeConflict, "En çok 10 çocuk eklenebilir")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.holidays":
		return newErr(protocol.CodeInvalidParams, "tatiller YYYY-AA-GG, en çok 120 gün olmalı ve çakışmamalı")
	case errors.Is(err, balance.ErrTooMany) && method == "balance.holidays":
		return newErr(protocol.CodeConflict, "En çok 20 tatil konabilir")
	case errors.Is(err, balance.ErrInvalid) && (method == "balance.hours" || method == "balance.homework"):
		return newErr(protocol.CodeInvalidParams, "windows 1-20 dilim, days 1-7, from ve to farklı HH:MM olmalı")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.taskSave":
		return newErr(protocol.CodeInvalidParams, "name 1-60 karakter, minutes 5-120 olmalı")
	case errors.Is(err, balance.ErrTooMany) && method == "balance.taskSave":
		return newErr(protocol.CodeConflict, "Bir hesaba en çok 20 görev konabilir")
	case errors.Is(err, balance.ErrNoLimit):
		return unavailableReason("Sürenin ekleneceği sınır yok; önce günlük süre koyun", "no_limit")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.breaks":
		return newErr(protocol.CodeInvalidParams, "every 0 ya da 15-240, length 1-60 olmalı; zorunlu mola için every gerekli")
	case errors.Is(err, balance.ErrInvalid) && method == "balance.week":
		return newErr(protocol.CodeInvalidParams, fmt.Sprintf("back 0-%d olmalı", balance.MaxWeeksBack))
	case errors.Is(err, balance.ErrInvalid) && method == "balance.category":
		return newErr(protocol.CodeInvalidParams, "category game, video, chat, study, none ya da boş olmalı")
	case errors.Is(err, balance.ErrTooMany) && method == "balance.category":
		return newErr(protocol.CodeConflict, "En çok 500 uygulamanın kategorisi seçilebilir")
	case errors.Is(err, balance.ErrInvalid) && strings.HasPrefix(method, "balance.gate"):
		return newErr(protocol.CodeInvalidParams, "mode open, allow ya da approve, rule allow, block ya da boş olmalı")
	case errors.Is(err, balance.ErrTooMany) && method == "balance.gateApp":
		return newErr(protocol.CodeConflict, "Listeye en çok 200 uygulama konabilir")
	case errors.Is(err, balance.ErrWeakApp):
		return unavailableReason("Bu uygulama yalnız dosya adından tanınıyor; istisna yapılamaz", "weak_app")
	case errors.Is(err, balance.ErrAnswered):
		return conflictReason("İstek yanıtlanmış ya da günü geçmiş", "answered")
	case errors.Is(err, balance.ErrTooSoon):
		return conflictReason("Yeniden istemek için birkaç dakika bekleyin", "too_soon")
	case errors.Is(err, balance.ErrInvalid):
		return newErr(protocol.CodeInvalidParams, "minutes 1-1440, action warn, lock, dim ya da sleep olmalı")
	case errors.Is(err, balance.ErrUnknown):
		return newErr(protocol.CodeInvalidParams, "hesap ya da sınır bulunamadı")
	case errors.Is(err, balance.ErrNoApp):
		return unavailableReason("Uygulama bulunamadı; bilgisayarda oturum açıkken yeniden deneyin", "no_app")
	case errors.Is(err, balance.ErrTooMany):
		return newErr(protocol.CodeConflict, "Bir hesaba en çok 50 sınır konabilir")
	case errors.Is(err, balance.ErrNoOtherAdmin):
		return unavailableReason("Bilgisayarda sınırsız başka bir yönetici hesabı olmalı", "no_other_admin")
	}
	s.d.Log.Error("süre sınırı işlemi yapılamadı", "method", method, "err", err)
	return newErr(protocol.CodeInternal, "Süre sınırı işlemi yapılamadı")
}

// ruleJSON, günlük sınırın ve kullanım saatinin ortak alanlarıdır.
func ruleJSON(r balance.RuleState) map[string]any {
	x := map[string]any{"id": r.ID, "action": r.Action, "skipped": r.Skipped}
	verdictJSON(x, r.Verdict)
	if r.Extra > 0 {
		x["extraSeconds"] = int(r.Extra / time.Second)
	}
	if q := r.Ask; q != nil {
		x["request"] = map[string]any{"id": q.ID, "at": q.At.UTC().Format(time.RFC3339), "state": q.State, "minutes": q.Minutes}
	}
	return x
}

func verdictJSON(x map[string]any, v balance.Verdict) {
	x["over"] = v.Over
	if !v.Endless {
		x["remainingSeconds"] = int(v.Remaining / time.Second)
	}
	if !v.Until.IsZero() { // hesabın dilimindeki saat; dilim yazılmaz
		x["until"] = v.Until.Format("2006-01-02T15:04:05")
	}
}

func nowJSON(n balance.Now) map[string]any {
	x := map[string]any{"reason": n.Reason}
	if n.Rule != 0 {
		x["rule"] = n.Rule
		verdictJSON(x, n.Verdict)
	}
	if n.App != "" {
		x["app"] = n.App
	}
	return x
}

func balanceJSON(list []balance.AccountState, p balance.ParentState) map[string]any {
	accounts := make([]map[string]any, 0, len(list))
	for _, a := range list {
		rules := make([]map[string]any, 0, len(a.Rules))
		for _, r := range a.Rules {
			x := ruleJSON(r)
			x["minutes"], x["todayMinutes"] = r.Minutes, r.Today
			if r.DayMinutes != (balance.DayMinutes{}) {
				x["dayMinutes"] = r.DayMinutes
			}
			if len(r.App.Keys) > 0 {
				x["app"] = map[string]any{"id": r.App.Keys[0], "name": r.App.Name}
				x["usedSeconds"] = int(r.Used / time.Second)
				if c := r.Category(); c != "" {
					x["category"] = c
				}
			}
			if r.OffDays != 0 {
				x["offDays"] = r.OffDays.List()
			}
			if r.Off {
				x["off"] = true
			}
			if r.Exempt {
				x["exempt"] = true
			}
			rules = append(rules, x)
		}
		exempt := make([]map[string]any, 0, len(a.Exempt))
		for _, e := range a.Exempt {
			exempt = append(exempt, map[string]any{"id": e.Keys[0], "name": e.Name})
		}
		x := map[string]any{"sid": a.SID, "name": a.Name, "admin": a.Admin, "current": a.Current,
			"day": a.Day, "usedSeconds": int(a.Used / time.Second), "rules": rules, "apps": usesJSON(a.Apps), "exempt": exempt, "now": nowJSON(a.Now)}
		if a.Hours != nil { // rules içinde değil: eski uygulama onu günlük sınır sanardı
			h := ruleJSON(*a.Hours)
			h["windows"] = windowsJSON(a.Hours.Hours)
			x["hours"] = h
		}
		if a.Kid {
			x["kid"], x["age"] = true, a.Age
		} else {
			x["profile"] = a.Profile
		}
		if a.Shared {
			x["shared"] = true
			x["child"] = [...]string{"always", "off", "on"}[a.Child]
		}
		gated := make([]map[string]any, 0, len(a.Gated))
		for _, g := range a.Gated {
			gated = append(gated, map[string]any{"id": g.Keys[0], "name": g.Name, "rule": g.Rule})
		}
		wants := make([]map[string]any, 0, len(a.Wants))
		for _, q := range a.Wants {
			wants = append(wants, map[string]any{"id": q.ID, "at": q.At.UTC().Format(time.RFC3339), "app": map[string]any{"id": q.Keys[0], "name": q.Name}})
		}
		x["gate"] = map[string]any{"mode": a.Gate, "apps": gated, "requests": wants}
		study := map[string]any{"windows": windowsJSON(a.Homework.Windows)}
		if a.Homework.On {
			study["on"], study["until"] = true, a.Homework.Until.Format("2006-01-02T15:04:05")
		}
		if a.Homework.Skipped {
			study["skipped"] = true
		}
		x["homework"], x["breaks"] = study, a.Breaks
		tasks := make([]map[string]any, 0, len(a.Tasks))
		for _, t := range a.Tasks {
			y := map[string]any{"id": t.ID, "name": t.Name, "minutes": t.Minutes, "daily": t.Daily}
			if t.App != "" {
				y["app"] = t.App
			}
			if t.State != "" {
				y["state"] = t.State
			}
			tasks = append(tasks, y)
		}
		x["tasks"] = tasks
		if a.Paused {
			x["paused"] = true
		}
		if a.Ahead {
			x["clockBehind"] = true
		}
		if a.Zone != "" {
			x["zone"] = a.Zone
		}
		accounts = append(accounts, x)
	}
	parent := map[string]any{"set": p.Set, "resetRemote": p.ResetRemote}
	if p.Account != "" {
		parent["account"] = p.Account
	}
	return map[string]any{"accounts": accounts, "parent": parent}
}

// BalanceChanged değişikliği iki kanala duyurur; alan taraf balance.get ile okur.
func (s *ControlServer) BalanceChanged() {
	s.guardRefresh() // ekrandaki kişi değişmiş olabilir
	s.reg.each(func(c *conn) { go c.sendEvent(eventBalance, struct{}{}) })
	if s.localEvent != nil {
		s.localEvent(eventBalance, struct{}{})
	}
}

// shortName hesabın bilgisayar adı olmadan yazımıdır.
func shortName(account string) string { return account[strings.LastIndexByte(account, '\\')+1:] }

// choiceName karartma ekranındaki seçimin günlükteki adıdır.
func choiceName(c string) string {
	switch c {
	case balance.ChoiceHalfHour, balance.ChoiceHour:
		return c + " dk açıldı"
	case balance.ChoiceFree:
		return "bugün serbest"
	case balance.ChoiceParent:
		return "ebeveyn kullanıyor"
	}
	return c
}

// BalanceEvent sayacın olaylarını günlüğe yazar; saat değişikliğini telefonlara da bildirir.
func (s *ControlServer) BalanceEvent(e balance.Event) {
	by := authz.Subject{ID: "system", Name: "Bilgisayar"}
	record := func(action, detail string) {
		if m := s.d.Authz; m != nil && m.Audit() != nil {
			m.Record(by, action, audit.ResultAllowed, detail)
		}
	}
	switch e.Kind {
	case balance.EventReached:
		who := e.Account
		if e.App != "" {
			who += ", " + e.App
		}
		if e.Hours {
			who += ", kullanım saati"
		}
		record("balance.reached", who+", "+actionName(e.Action))
	case balance.EventAsk:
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
	case balance.EventAskDone:
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ClearAsk(e.Ask)
		}
	case balance.EventUnlock:
		record("balance.unlock", e.Account+", "+choiceName(e.Action))
	case balance.EventChildOn:
		// Ebeveynin bilgisayarda açık bıraktığı yetki çocuğa geçmesin.
		if m := s.d.Authz; m != nil {
			m.EndLocal()
		}
	case balance.EventBadPassword:
		if m := s.d.Authz; m != nil && m.Audit() != nil {
			m.Record(by, "balance.unlock", audit.ResultDenied, e.Account+", parola yanlış")
		}
	case balance.EventShadeClosed:
		record("balance.shadeClosed", e.Account)
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ParentAlert("closed", shortName(e.Account), 0)
		}
	case balance.EventOff:
		m := int(e.Off / time.Minute)
		record("balance.off", fmt.Sprintf("%d dk", m))
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ParentAlert("off", "", m)
		}
	case balance.EventNewAccount:
		record("balance.newAccount", e.Account)
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ParentAlert("account", shortName(e.Account), 0)
		}
	case balance.EventClock:
		dir := "ileri"
		if e.Jump < 0 {
			dir = "geri"
		}
		record("balance.clock", fmt.Sprintf("%d dk %s", int(e.Jump.Abs().Round(time.Minute)/time.Minute), dir))
		if s.d.ClockAlerts != nil {
			s.d.ClockAlerts.ClockChanged(e.Jump > 0)
		}
	}
}
