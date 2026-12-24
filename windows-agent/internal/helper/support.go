package helper

import (
	"context"
	"encoding/json"
	"log/slog"
	"slices"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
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
	// ekranda değilse hata döner.
	CallIndicator(active bool, name string, media []string) error
	// CallIndicatorShown göstergenin ve düğmenin ekranda ve yanıt verir olduğudur.
	CallIndicatorShown() bool
	// CallEndPressed son açılıştan beri Bitir'e basıldığıdır.
	CallEndPressed() bool
	NotifyCall(name string, started bool) error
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

// callQuestion kabul sorusunun metnidir.
func callQuestion(name string, media []string) string {
	if name == "" {
		name = "Bağlı kumanda"
	}
	var b strings.Builder
	b.WriteString(name + " bu bilgisayarla sesli görüşme istiyor.\n\nKabul ederseniz:\n")
	if slices.Contains(media, "pcMic") {
		b.WriteString("  •  Bu bilgisayarın mikrofonu açılır; " + name + " sizi duyar.\n")
	}
	if slices.Contains(media, "adminMic") {
		b.WriteString("  •  " + name + " adlı cihazdan gelen sesi duyarsınız.\n")
	}
	b.WriteString("\nGörüşme kaydedilmez. Ekranın üstündeki Bitir düğmesiyle istediğiniz an bitirebilirsiniz.\n\nKabul ediyor musunuz?")
	return b.String()
}

func shorten(s string, n int) string {
	if r := []rune(s); len(r) > n {
		return string(r[:n])
	}
	return s
}

// WithSupport, support.* isteklerini işler; kalanını next'e verir.
func WithSupport(ops SupportOps, log *slog.Logger, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if !strings.HasPrefix(method, "support.") {
			return next(ctx, method, params)
		}
		var p struct {
			Name      string   `json:"name"`
			Media     []string `json:"media"`
			TimeoutMs int64    `json:"timeoutMs"`
			Active    bool     `json:"active"`
			Started   bool     `json:"started"`
			Ticket    string   `json:"ticket"`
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
				return confirmResult{Reason: "locked"}, nil
			}
			yes, timedOut, err := ops.AskCall(callQuestion(p.Name, p.Media), time.Duration(p.TimeoutMs)*time.Millisecond)
			switch {
			case err != nil:
				return fail("Görüşme sorusu gösterilemedi", err)
			case timedOut:
				return confirmResult{Reason: "timeout"}, nil
			case !yes:
				return confirmResult{Reason: "rejected"}, nil
			}
			return confirmResult{Approved: true}, nil
		case "support.dismiss":
			ops.DismissCall()
			return struct{}{}, nil
		case "support.indicator":
			if p.Active && ops.Locked() {
				return nil, unavailable("Ekran kilitli")
			}
			if err := ops.CallIndicator(p.Active, p.Name, p.Media); err != nil {
				return fail("Görüşme göstergesi açılamadı", err)
			}
			return struct{}{}, nil
		case "support.watch":
			return map[string]string{"reason": watchCall(ctx, ops)}, nil
		case "support.notify":
			if err := ops.NotifyCall(p.Name, p.Started); err != nil {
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
