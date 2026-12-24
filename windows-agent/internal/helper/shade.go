package helper

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"strings"

	"remotecontrol/windows-agent/internal/ipc"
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
}

// ask, parola kutusunun üstündeki yazıdır.
func (v ShadeView) ask() string {
	if v.Password == "windows" {
		if v.Account == "" {
			return "Yönetici hesabının Windows şifresi"
		}
		return cleanApp(v.Account[strings.LastIndexByte(v.Account, '\\')+1:]) + " hesabının Windows şifresi"
	}
	return "Ebeveyn şifresi"
}

func (v ShadeView) title() string {
	if v.Paused {
		return "Ara verildi"
	}
	if v.Break {
		return "Mola zamanı"
	}
	if v.Homework {
		return "Ödev saati"
	}
	if v.Blocked {
		if v.Ask != "closed" {
			return "“" + cleanApp(v.App) + "” için izin gerekiyor"
		}
		return "“" + cleanApp(v.App) + "” bu hesapta kapalı"
	}
	if v.Hours {
		return "Kullanım saati doldu"
	}
	if v.App != "" {
		return "“" + cleanApp(v.App) + "” için bugünkü süre doldu"
	}
	return "Bugünkü bilgisayar süresi doldu"
}

func (v ShadeView) body() string {
	if v.Paused {
		return "Bilgisayara telefondan ara verildi. Telefondan devam ettirilince ya da gece yarısı ekran açılır.\nBu arada süreniz işlemez ve açık programlarınız kapanmaz."
	}
	if v.Break {
		return "Ayağa kalkın, biraz hareket edin ve uzaklara bakın.\nEkran " + cleanApp(v.Until) + " olunca açılır. Bu arada süreniz işlemez ve programlarınız kapanmaz."
	}
	if v.Homework {
		return "“" + cleanApp(v.App) + "” ödev saatinde kapalı. Bitiş: " + cleanApp(v.Until) + ".\nDers uygulamalarını kullanabilirsiniz."
	}
	if v.Blocked {
		s := "Bu uygulamayı ebeveyniniz kapattı."
		switch v.Ask {
		case "":
			s = "Ebeveyniniz izin verince açılır."
		case "pending":
			s = "İzin istendi, yanıt bekleniyor."
		}
		return s + "\nÖteki uygulamaları kullanabilirsiniz."
	}
	s := "Günlük sınır: " + spell(v.Minutes) + ". Yeni süre gece yarısı başlar."
	if v.Hours {
		s = "Bilgisayar yeniden şu zaman kullanılabilir: " + cleanApp(v.Until) + "."
	}
	if v.App != "" {
		s += "\nÖteki uygulamaları kullanabilirsiniz."
	} else {
		s += "\nAçık programlarınız kapanmadı."
	}
	switch v.Ask {
	case "pending":
		s += "\n\nEk süre istendi, yanıt bekleniyor."
	case "denied":
		s += "\n\nEk süre isteğiniz reddedildi."
	}
	return s
}

func spell(minutes int) string {
	h, m := minutes/60, minutes%60
	switch {
	case h == 0:
		return fmt.Sprintf("%d dakika", m)
	case m == 0:
		return fmt.Sprintf("%d saat", h)
	}
	return fmt.Sprintf("%d saat %d dakika", h, m)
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
