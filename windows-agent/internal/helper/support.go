package helper

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"sync/atomic"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// SupportOps, görüşmenin bilgisayardaki yüzüdür (ADR-0067).
type SupportOps interface {
	Locked() bool
	// AskCall kabul sorusunu gösterir; süre dolarsa timedOut.
	AskCall(body string, timeout time.Duration) (yes, timedOut bool, err error)
	// DismissCall açık soruyu "Hayır" ile kapatır.
	DismissCall()
	// CallIndicator göstergeyi ve Bitir düğmesini açar, günceller ya da kapatır. Pencereler
	// ekranda değilse hata döner. seconds: ortamların açılmasına kalan süre (ADR-0116), 0: açık;
	// coming: süren görüşmeye o sürede eklenecekler.
	CallIndicator(active bool, name string, media, coming []string, seconds int) error
	// CallIndicatorShown göstergenin ve düğmenin ekranda ve yanıt verir olduğudur.
	CallIndicatorShown() bool
	// CallEndPressed son açılıştan beri Bitir'e basıldığıdır.
	CallEndPressed() bool
	// NotifyCall görüşmeyi bildirir; kind: starting, started, adding ya da ended.
	NotifyCall(name, kind string) error
	// OpenCall masaüstü uygulamasını görüşme biletiyle açar.
	OpenCall(ticket string) error
	// KillApp yanıt vermeyen masaüstü uygulamasını kapatır.
	KillApp() error
}

const (
	watchPoll = 250 * time.Millisecond
	watchHold = 5 * time.Second
	maxTicket = 64
)

// callQuestion bir kabul sorusudur; onaylanırsa yalnız media açılır.
type callQuestion struct {
	media []string
	body  string
}

// callQuestions kabul sorularıdır: ses ve görüntü ayrı sorulur ki biri reddedilebilsin.
func callQuestions(name string, media []string) []callQuestion {
	if name == "" {
		name = lang.T("Bağlı kumanda", "A connected controller")
	}
	ask := func(head string, lines map[string]string, order ...string) (callQuestion, bool) {
		var q callQuestion
		var b strings.Builder
		b.WriteString(fmt.Sprintf(head, name) + lang.T("\n\nKabul ederseniz:\n", "\n\nIf you accept:\n"))
		for _, m := range order {
			if slices.Contains(media, m) {
				q.media = append(q.media, m)
				b.WriteString("  •  " + fmt.Sprintf(lines[m], name) + "\n")
			}
		}
		b.WriteString(lang.T("\nGörüşme kaydedilmez. Ekranın üstündeki Bitir düğmesiyle istediğiniz an bitirebilirsiniz.\n\nKabul ediyor musunuz?",
			"\nThe call isn't recorded. You can end it at any time with the End button at the top of the screen.\n\nDo you accept?"))
		q.body = b.String()
		return q, len(q.media) > 0
	}
	var out []callQuestion
	if q, ok := ask(lang.T("%s bu bilgisayarla sesli görüşme istiyor.", "%s wants an audio call with this computer."), map[string]string{
		"pcMic":    lang.T("Bu bilgisayarın mikrofonu açılır, %s sizi duyar.", "This computer's microphone turns on and %s hears you."),
		"adminMic": lang.T("%s adlı cihazdan gelen sesi duyarsınız.", "You hear the sound coming from %s."),
	}, "pcMic", "adminMic"); ok {
		out = append(out, q)
	}
	if q, ok := ask(lang.T("%s bu bilgisayarla görüntülü görüşme istiyor.", "%s wants a video call with this computer."), map[string]string{
		"pcCam":    lang.T("Bu bilgisayarın kamerası açılır, %s sizi görür.", "This computer's camera turns on and %s sees you."),
		"adminCam": lang.T("%s adlı cihazın kamerasını görürsünüz.", "You see the camera of %s."),
	}, "pcCam", "adminCam"); ok {
		out = append(out, q)
	}
	return out
}

// callResult kabulün sonucudur; Media kabul edilen ortamlardır.
type callResult struct {
	Approved bool     `json:"approved"`
	Reason   string   `json:"reason,omitempty"`
	Media    []string `json:"media,omitempty"`
}

// askCall soruları sırayla sorar; hepsinin toplam süresi timeout'tur. Yanıtlanmayan soru rettir.
func askCall(ops SupportOps, name string, media []string, timeout time.Duration, dismissed func() bool) (callResult, error) {
	res := callResult{Reason: "rejected"}
	deadline := time.Now().Add(timeout)
	for _, q := range callQuestions(name, media) {
		left := time.Until(deadline)
		if dismissed() || ops.Locked() || left <= 0 {
			break
		}
		yes, timedOut, err := ops.AskCall(q.body, left)
		if err != nil {
			return callResult{}, err
		}
		if yes {
			res.Media = append(res.Media, q.media...)
		}
		if timedOut {
			res.Reason = "timeout"
			break
		}
	}
	if dismissed() {
		return callResult{Reason: "rejected"}, nil
	}
	if len(res.Media) > 0 {
		res.Approved, res.Reason = true, ""
	}
	return res, nil
}

func shorten(s string, n int) string {
	if r := []rune(s); len(r) > n {
		return string(r[:n])
	}
	return s
}

// WithSupport, support.* isteklerini işler; kalanını next'e verir.
func WithSupport(ops SupportOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	var asking, dismissed atomic.Bool
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if !strings.HasPrefix(method, "support.") {
			return next(ctx, method, params)
		}
		var p struct {
			Name      string   `json:"name"`
			Media     []string `json:"media"`
			TimeoutMs int64    `json:"timeoutMs"`
			Active    bool     `json:"active"`
			Kind      string   `json:"kind"`
			Coming    []string `json:"coming"`
			Ticket    string   `json:"ticket"`
			Seconds   int      `json:"seconds"`
		}
		if json.Unmarshal(params, &p) != nil {
			return nil, invalid("Parametreler çözülemedi")
		}
		p.Name = shorten(p.Name, 64)
		fail := func(msg string, err error) (any, *protocol.Error) {
			log.Warn(msg, "err", err)
			return nil, unavailable(msg)
		}
		switch method {
		case "support.confirm":
			if ops.Locked() {
				return callResult{Reason: "locked"}, nil
			}
			dismissed.Store(false)
			asking.Store(true)
			defer asking.Store(false)
			res, err := askCall(ops, p.Name, p.Media, time.Duration(p.TimeoutMs)*time.Millisecond, dismissed.Load)
			if err != nil {
				return fail("Görüşme sorusu gösterilemedi", err)
			}
			return res, nil
		case "support.dismiss":
			dismissed.Store(true)
			// İki sorunun arasına denk gelirse sonraki de kapansın.
			for end := time.Now().Add(2 * time.Second); asking.Load() && time.Now().Before(end); time.Sleep(20 * time.Millisecond) {
				ops.DismissCall()
			}
			return struct{}{}, nil
		case "support.ready":
			return map[string]bool{"locked": ops.Locked()}, nil
		case "support.indicator":
			if p.Active && ops.Locked() {
				return nil, unavailable("Ekran kilitli")
			}
			if err := ops.CallIndicator(p.Active, p.Name, p.Media, p.Coming, p.Seconds); err != nil {
				return fail("Görüşme göstergesi açılamadı", err)
			}
			return struct{}{}, nil
		case "support.watch":
			return map[string]string{"reason": watchCall(ctx, ops)}, nil
		case "support.notify":
			if err := ops.NotifyCall(p.Name, p.Kind); err != nil {
				return fail("Görüşme bildirimi gösterilemedi", err)
			}
			return struct{}{}, nil
		case "support.open":
			if p.Ticket == "" || len(p.Ticket) > maxTicket {
				return nil, invalid("ticket gerekli")
			}
			if err := ops.OpenCall(p.Ticket); err != nil {
				return fail("Masaüstü uygulaması açılamadı", err)
			}
			return struct{}{}, nil
		case "support.kill":
			if err := ops.KillApp(); err != nil {
				return fail("Masaüstü uygulaması kapatılamadı", err)
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "Bilinmeyen metot: " + method}
	}
}

// watchCall görüşmeyi bitirecek bir şey olana ya da süre dolana dek bekler.
func watchCall(ctx context.Context, ops SupportOps) string {
	t := time.NewTicker(watchPoll)
	defer t.Stop()
	for end := time.Now().Add(watchHold); time.Now().Before(end); {
		switch {
		case ops.CallEndPressed():
			return "user_ended"
		case ops.Locked():
			return "locked"
		case !ops.CallIndicatorShown():
			return "indicator_lost"
		}
		select {
		case <-ctx.Done():
			return ""
		case <-t.C:
		}
	}
	return ""
}
