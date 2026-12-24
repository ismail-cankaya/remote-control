package helper

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"strings"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
)

// ShadeView, karartılan ekranda yazandır (ADR-0069).
type ShadeView struct {
	App     string `json:"app"` // boş: bilgisayarın tamamı
	Minutes int    `json:"minutes"`
	Ask     string `json:"ask"` // ek süre isteğinin durumu; boş: istenmedi
	// Hours: günlük sınır değil kullanım saati doldu; Until yeniden açılacağı an ("yarın 09:00").
	Hours bool   `json:"hours"`
	Until string `json:"until"`
	// Password doluysa ekran parolayla açılır (ADR-0070): "parent" ebeveyn parolası, "windows"
	// Account hesabının Windows parolası.
	Password string `json:"password"`
	Account  string `json:"account"`
	// Paused: süre dolmadı, telefondan ara verildi (ADR-0076).
	Paused bool `json:"paused"`
	// Blocked: süre dolmadı, App bu hesapta kapalı (ADR-0077).
	Blocked bool `json:"blocked"`
	// Homework: yalnız ödev saatinde kapalı, Until biteceği an (ADR-0080).
	Homework bool `json:"homework"`
	// Break: zorunlu mola, Until'de biter (ADR-0082).
	Break bool `json:"break"`
	// Lang: yazıların dili (ADR-0093); boş: süreç başlarken verilen.
	Lang string `json:"lang"`
}

// ask, parola kutusunun üstündeki yazıdır.
func (v ShadeView) ask() string {
	if v.Password == "windows" {
		if v.Account == "" {
			return lang.T("Yönetici hesabının Windows şifresi", "Windows password of the administrator account")
		}
		return fmt.Sprintf(lang.T("%s hesabının Windows şifresi", "Windows password of %s"), cleanApp(v.Account[strings.LastIndexByte(v.Account, '\\')+1:]))
	}
	return lang.T("Ebeveyn şifresi", "Parent password")
}

func (v ShadeView) title() string {
	app := "“" + cleanApp(v.App) + "”"
	switch {
	case v.Paused:
		return lang.T("Ara verildi", "Paused")
	case v.Break:
		return lang.T("Mola zamanı", "Time for a break")
	case v.Homework:
		return lang.T("Ödev saati", "Homework time")
	case v.Blocked && v.Ask != "closed":
		return fmt.Sprintf(lang.T("%s için izin gerekiyor", "%s needs permission"), app)
	case v.Blocked:
		return fmt.Sprintf(lang.T("%s bu hesapta kapalı", "%s is closed for this account"), app)
	case v.Hours:
		return lang.T("Kullanım saati doldu", "Allowed hours are over")
	case v.App != "":
		return fmt.Sprintf(lang.T("%s için bugünkü süre doldu", "Today's time for %s is up"), app)
	}
	return lang.T("Bugünkü bilgisayar süresi doldu", "Today's computer time is up")
}

func (v ShadeView) body() string {
	others := lang.T("\nÖteki uygulamaları kullanabilirsiniz.", "\nYou can use the other apps.")
	switch {
	case v.Paused:
		return lang.T("Bilgisayara telefondan ara verildi. Telefondan devam ettirilince ya da gece yarısı ekran açılır.\nBu arada süreniz işlemez ve açık programlarınız kapanmaz.",
			"The computer was paused from the phone. The screen comes back when it is resumed from the phone or at midnight.\nMeanwhile your time doesn't run and your open programs aren't closed.")
	case v.Break:
		return fmt.Sprintf(lang.T("Ayağa kalkın, biraz hareket edin ve uzaklara bakın.\nEkran %s olunca açılır. Bu arada süreniz işlemez ve programlarınız kapanmaz.",
			"Stand up, move around a little and look into the distance.\nThe screen comes back at %s. Meanwhile your time doesn't run and your programs aren't closed."), cleanApp(v.Until))
	case v.Homework:
		return fmt.Sprintf(lang.T("“%s” ödev saatinde kapalı. Bitiş: %s.\nDers uygulamalarını kullanabilirsiniz.",
			"“%s” is closed during homework time. Ends: %s.\nYou can use study apps."), cleanApp(v.App), cleanApp(v.Until))
	case v.Blocked:
		s := lang.T("Bu uygulamayı ebeveyniniz kapattı.", "A parent closed this app.")
		switch v.Ask {
		case "":
			s = lang.T("Ebeveyniniz izin verince açılır.", "It opens when a parent allows it.")
		case "pending":
			s = lang.T("İzin istendi, yanıt bekleniyor.", "Permission requested, waiting for an answer.")
		}
		return s + others
	}
	s := fmt.Sprintf(lang.T("Günlük sınır: %s. Yeni süre gece yarısı başlar.", "Daily limit: %s. New time starts at midnight."), spell(v.Minutes))
	if v.Hours {
		s = fmt.Sprintf(lang.T("Bilgisayar yeniden şu zaman kullanılabilir: %s.", "The computer can be used again: %s."), cleanApp(v.Until))
	}
	if v.App != "" {
		s += others
	} else {
		s += lang.T("\nAçık programlarınız kapanmadı.", "\nYour open programs weren't closed.")
	}
	switch v.Ask {
	case "pending":
		s += lang.T("\n\nEk süre istendi, yanıt bekleniyor.", "\n\nMore time requested, waiting for an answer.")
	case "denied":
		s += lang.T("\n\nEk süre isteğiniz reddedildi.", "\n\nYour request for more time was declined.")
	}
	return s
}

func spell(minutes int) string {
	h, m := minutes/60, minutes%60
	switch {
	case h == 0:
		return fmt.Sprintf(lang.T("%d dakika", "%d min"), m)
	case m == 0:
		return fmt.Sprintf(lang.T("%d saat", "%d h"), h)
	}
	return fmt.Sprintf(lang.T("%d saat %d dakika", "%d h %d min"), h, m)
}

// ShadeOps, karartma penceresidir.
type ShadeOps interface {
	// Show asked döner: son çağrıdan beri "Ek süre iste" düğmesine basıldı.
	Show(ShadeView) (asked bool, err error)
	Hide()
	// Wait önceki yanıtı ekrana verir; parola yazılınca ya da seçim yapılınca döner, bir süre
	// bir şey olmazsa boş döner.
	Wait(context.Context, ShadeReply) ShadeInput
	// Front öndeki uygulamadır; uygulama listesi olmadan tanınır.
	Front() (FrontApp, bool)
}

// ShadeHandler `rc-session --shade` sürecinin isteklerini işler.
func ShadeHandler(ops ShadeOps, log *slog.Logger) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		switch method {
		case "shade.show":
			var v ShadeView
			if json.Unmarshal(params, &v) != nil || v.Minutes < 1 && !v.Hours && !v.Paused && !v.Break && (!v.Blocked || v.App == "") {
				return nil, invalid("karartma geçersiz")
			}
			if v.Lang != "" {
				lang.Set(v.Lang)
			}
			asked, err := ops.Show(v)
			if err != nil {
				log.Error("ekran karartılamadı", "err", err)
				return nil, unavailable("Ekran karartılamadı")
			}
			return map[string]any{"asked": asked}, nil
		case "shade.wait":
			var r ShadeReply
			if json.Unmarshal(params, &r) != nil {
				return nil, invalid("yanıt geçersiz")
			}
			return ops.Wait(ctx, r), nil
		case "shade.hide":
			ops.Hide()
			return struct{}{}, nil
		case "shade.front":
			if a, ok := ops.Front(); ok && a.Shade {
				return map[string]any{"shade": true}, nil
			} else if ok {
				return map[string]any{"app": a}, nil
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "bilinmeyen metot: " + method}
	}
}
