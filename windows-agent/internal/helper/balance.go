package helper

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/ipc"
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

var noticeActions = map[string]struct{ now, later string }{
	"lock":  {"ekran kilitlenir", "ekran kilitlenecek"},
	"dim":   {"ekran karartılır", "ekran karartılacak"},
	"sleep": {"bilgisayar uyur", "bilgisayar uyuyacak"},
}

// text uyarının metni ve görünme süresidir.
func (n balanceNotice) text() (title, body string, show time.Duration) {
	subject := "bilgisayar"
	if n.App != "" {
		subject = "“" + cleanApp(n.App) + "”"
	}
	switch n.Kind {
	case "granted":
		return "Ek süre verildi", fmt.Sprintf("Bugün için %d dakika eklendi", (n.Left+59)/60) + forApp(n.App) + ".", 20 * time.Second
	case "denied":
		return "Ek süre verilmedi", "İsteğiniz reddedildi" + forApp(n.App) + ".", 20 * time.Second
	case "eyes":
		return "Gözlerinizi dinlendirin", "20 dakikadır ekrana bakıyorsunuz. 20 saniye boyunca uzak bir noktaya bakın.", 20 * time.Second
	case "break":
		return "Mola zamanı", fmt.Sprintf("Uzun süredir ekran başındasınız. %d dakika ara verin.", (n.Left+59)/60), 30 * time.Second
	case "breakSoon":
		return "Mola yaklaşıyor", fmt.Sprintf("%d saniye sonra ekran %d dakikalığına kararır; işinizi kaydedin.", n.In, (n.Left+59)/60), 30 * time.Second
	case "soon":
		left := fmt.Sprintf("%d dakika", (n.Left+59)/60)
		if n.Left <= 60 {
			left = "1 dakikadan az"
		}
		body = "Bugünkü " + subject + " sürenizin bitmesine " + left + " kaldı."
		if n.Hours {
			body = "Kullanım saatinizin bitmesine " + left + " kaldı."
		}
		if what, ok := noticeActions[n.Action]; ok {
			body += " Süre dolunca " + what.now + "; işinizi kaydedin."
			if n.App != "" {
				body = strings.Replace(body, "Süre dolunca", "Süre dolunca bu uygulama öndeyken", 1)
			}
		}
		return "Süre azalıyor", body, 20 * time.Second
	}
	title, body = "Süre doldu", "Bugünkü "+subject+" süreniz doldu."
	if n.Hours {
		title, body = "Kullanım saati doldu", "Bilgisayar şu an kullanım saatleri dışında."
	}
	if n.In > 0 {
		if n.App != "" {
			body += fmt.Sprintf(" Uygulamayı kapatın; açık kalırsa %d saniye sonra %s.", n.In, noticeActions[n.Action].later)
		} else {
			body += fmt.Sprintf(" %d saniye sonra %s; işinizi kaydedin.", n.In, noticeActions[n.Action].later)
		}
		return title, body, time.Duration(n.In) * time.Second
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
