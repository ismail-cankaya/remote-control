package helper

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// BalanceOps, süre sınırının oturumdaki işleridir (ADR-0068).
type BalanceOps interface {
	// Idle, son tuş ya da fare hareketinden beri geçen süredir.
	Idle() time.Duration
	// Sound: şu an ses çalıyor.
	Sound() bool
	// Front öndeki uygulamadır; bilinmiyorsa ya da masaüstüyse ok false.
	Front() (app FrontApp, ok bool)
	// Resolve uygulama listesindeki kimliği çevirir.
	Resolve(id string) (FrontApp, error)
	// Installed uygulama listesindekilerin kimlikleridir; liste hazır değilse ErrAppsNotReady.
	Installed() ([]FrontApp, error)
	// ShowNotice uyarıyı odağı almadan gösterir; yenisi eskisinin yerine geçer.
	// ask doluysa uyarıda "Ek süre iste" düğmesi vardır.
	ShowNotice(title, body string, ask int64, d time.Duration) error
	// Asked, düğmeye basılan uyarının kuralıdır; bir kez verilir.
	Asked() int64
}

type balanceNotice struct {
	Kind   string `json:"kind"`
	Left   int    `json:"leftSeconds"`
	Action string `json:"action"`
	In     int    `json:"inSeconds"`
	App    string `json:"app"`   // boş: bilgisayarın tamamı
	Ask    int64  `json:"ask"`   // ek süre istenebilecek kural; 0: düğme yok
	Hours  bool   `json:"hours"` // kullanım saati uyarısı
}

type noticeAction struct{ now, later string }

func noticeActionOf(a string) (noticeAction, bool) {
	switch a {
	case "lock":
		return noticeAction{lang.T("ekran kilitlenir", "the screen locks"), lang.T("ekran kilitlenecek", "the screen will lock")}, true
	case "dim":
		return noticeAction{lang.T("ekran karartılır", "the screen goes black"), lang.T("ekran karartılacak", "the screen will go black")}, true
	case "sleep":
		return noticeAction{lang.T("bilgisayar uyur", "the computer goes to sleep"), lang.T("bilgisayar uyuyacak", "the computer will go to sleep")}, true
	}
	return noticeAction{}, false
}

// text uyarının metni ve görünme süresidir.
func (n balanceNotice) text() (title, body string, show time.Duration) {
	subject := lang.T("bilgisayar", "computer")
	if n.App != "" {
		subject = "“" + cleanApp(n.App) + "”"
	}
	minutes := (n.Left + 59) / 60
	action, acts := noticeActionOf(n.Action)
	switch n.Kind {
	case "granted":
		return lang.T("Ek süre verildi", "More time given"), fmt.Sprintf(lang.T("Bugün için %d dakika eklendi", "%d minutes added for today"), minutes) + forApp(n.App) + ".", 20 * time.Second
	case "denied":
		return lang.T("Ek süre verilmedi", "No more time given"), lang.T("İsteğiniz reddedildi", "Your request was declined") + forApp(n.App) + ".", 20 * time.Second
	case "eyes":
		return lang.T("Gözlerinizi dinlendirin", "Rest your eyes"),
			lang.T("20 dakikadır ekrana bakıyorsunuz. 20 saniye boyunca uzak bir noktaya bakın.", "You have been looking at the screen for 20 minutes. Look at something far away for 20 seconds."), 20 * time.Second
	case "break":
		return lang.T("Mola zamanı", "Time for a break"), fmt.Sprintf(lang.T("Uzun süredir ekran başındasınız. %d dakika ara verin.", "You have been at the screen for a long time. Take a break for %d min."), minutes), 30 * time.Second
	case "breakSoon":
		return lang.T("Mola yaklaşıyor", "Break coming up"), fmt.Sprintf(lang.T("%d saniye sonra ekran %d dakikalığına kararır; işinizi kaydedin.", "In %d seconds the screen goes black for %d min; save your work."), n.In, minutes), 30 * time.Second
	case "soon":
		left := fmt.Sprintf(lang.T("%d dakika", "%d min"), minutes)
		if n.Left <= 60 {
			left = lang.T("1 dakikadan az", "Less than 1 minute")
		}
		body = fmt.Sprintf(lang.T("Bugünkü %[1]s sürenizin bitmesine %[2]s kaldı.", "%[2]s left of today's %[1]s time."), subject, left)
		if n.Hours {
			body = fmt.Sprintf(lang.T("Kullanım saatinizin bitmesine %s kaldı.", "%s left until your allowed hours end."), left)
		}
		if acts {
			over := lang.T("Süre dolunca", "When time is up,")
			if n.App != "" {
				over = lang.T("Süre dolunca bu uygulama öndeyken", "When time is up and this app is in front,")
			}
			body += " " + over + " " + action.now + lang.T("; işinizi kaydedin.", "; save your work.")
		}
		return lang.T("Süre azalıyor", "Time is running out"), body, 20 * time.Second
	}
	title, body = lang.T("Süre doldu", "Time is up"), fmt.Sprintf(lang.T("Bugünkü %s süreniz doldu.", "Today's %s time is up."), subject)
	if n.Hours {
		title, body = lang.T("Kullanım saati doldu", "Allowed hours are over"), lang.T("Bilgisayar şu an kullanım saatleri dışında.", "It is outside the computer's allowed hours.")
	}
	if n.In > 0 {
		f := lang.T(" %d saniye sonra %s; işinizi kaydedin.", " In %d seconds %s; save your work.")
		if n.App != "" {
			f = lang.T(" Uygulamayı kapatın; açık kalırsa %d saniye sonra %s.", " Close the app; if it stays open, in %d seconds %s.")
		}
		return title, body + fmt.Sprintf(f, n.In, action.later), time.Duration(n.In) * time.Second
	}
	return title, body, 30 * time.Second
}

func forApp(app string) string {
	if app == "" {
		return ""
	}
	return " (" + cleanApp(app) + ")"
}

// WithBalance, balance.activity, balance.resolve ve balance.notice isteklerini işler; kalanını next'e verir.
func WithBalance(ops BalanceOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch method {
		case "balance.activity":
			r := map[string]any{"idleSeconds": int(ops.Idle() / time.Second), "sound": ops.Sound()}
			if a, ok := ops.Front(); ok && a.Shade {
				r["shade"] = true
			} else if ok {
				r["app"] = a
			}
			if id := ops.Asked(); id != 0 {
				r["ask"] = id
			}
			return r, nil
		case "balance.installed":
			list, err := ops.Installed()
			if err != nil {
				return nil, unavailable("Uygulama listesi hazırlanıyor")
			}
			return map[string]any{"apps": list}, nil
		case "balance.resolve":
			var p struct {
				ID string `json:"id"`
			}
			if json.Unmarshal(params, &p) != nil || p.ID == "" || len(p.ID) > apps.MaxIDLen {
				return nil, invalid("uygulama kimliği geçersiz")
			}
			a, err := ops.Resolve(p.ID)
			switch {
			case errors.Is(err, ErrAppUnknown):
				return nil, invalid("Uygulama listede yok; listeyi yenileyin")
			case err != nil:
				return nil, unavailable("Uygulama listesi hazırlanıyor")
			}
			return a, nil
		case "balance.notice":
			var n balanceNotice
			if json.Unmarshal(params, &n) != nil || !slices.Contains([]string{"soon", "over", "granted", "denied", "break", "breakSoon", "eyes"}, n.Kind) || n.Left < 0 || n.In < 0 {
				return nil, invalid("uyarı geçersiz")
			}
			title, body, show := n.text()
			if err := ops.ShowNotice(title, body, n.Ask, show); err != nil {
				log.Warn("süre uyarısı gösterilemedi", "err", err)
				return nil, unavailable("Uyarı gösterilemedi")
			}
			return struct{}{}, nil
		}
		return next(ctx, method, params)
	}
}
