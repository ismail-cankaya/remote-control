//go:build windows

package helper

import "testing"

func TestIndicatorText(t *testing.T) {
	for want, n := range map[string]indicatorNote{
		"● Mikrofon açık — Telefon":                                                                     {call: true, callName: "Telefon", callMedia: []string{"pcMic", "adminMic"}},
		"● Görüşme sürüyor — Telefon":                                                                   {call: true, callName: "Telefon", callMedia: []string{"adminMic"}},
		"● Mikrofon açık, ses dinleniyor — Telefon":                                                     {call: true, callName: "Telefon", callMedia: []string{"pcMic"}, audio: true, audioViewer: "Tablet"},
		"● Kamera açık — Telefon":                                                                       {call: true, callName: "Telefon", callMedia: []string{"pcCam", "adminMic"}},
		"● Kamera ve mikrofon açık — Telefon":                                                           {call: true, callName: "Telefon", callMedia: []string{"pcMic", "pcCam"}},
		"● Görüşme 5 saniye sonra başlıyor, mikrofon açılacak — Telefon":                                {call: true, callName: "Telefon", callMedia: []string{"pcMic"}, callIn: 5},
		"● Görüşme 1 saniye sonra başlıyor, kamera ve mikrofon açılacak, ekranınız izleniyor — Telefon": {call: true, callName: "Telefon", callMedia: []string{"pcMic", "pcCam"}, callIn: 1, screen: true, screenViewer: "Telefon"},
		"● Mikrofon açık, 4 saniye sonra kamera açılacak — Telefon":                                     {call: true, callName: "Telefon", callMedia: []string{"pcMic"}, callComing: []string{"pcCam", "adminCam"}, callIn: 4},
		"● Mikrofon açık, 2 saniye sonra karşının görüntüsü gelecek — Telefon":                          {call: true, callName: "Telefon", callMedia: []string{"pcMic"}, callComing: []string{"adminCam"}, callIn: 2},
		"● Görüşme 3 saniye sonra başlıyor — Telefon":                                                   {call: true, callName: "Telefon", callMedia: []string{"adminMic"}, callIn: 3},
		"● Ekranınız uzaktan izleniyor — Telefon":                                                       {screen: true, screenViewer: "Telefon"},
		"● Ekranınız izleniyor, ses dinleniyor — Telefon":                                               {screen: true, audio: true, screenViewer: "Telefon", audioViewer: "Telefon"},
		"● Mikrofon açık, ekranınız izleniyor — Telefon":                                                {call: true, callName: "Telefon", callMedia: []string{"pcMic"}, screen: true},
		"● Mikrofon açık, ekranınız izleniyor (Tablet) — Telefon":                                       {call: true, callName: "Telefon", callMedia: []string{"pcMic"}, screen: true, screenViewer: "Tablet"},
	} {
		if got := n.text(); got != want || !n.active() {
			t.Errorf("%q, beklenen %q", got, want)
		}
	}
}

// Göstergeyi gizlemek (yönetici bağlantısı) yalnız ekran nedenini kaldırır; görüşmeninki durur.
func TestHiddenScreenKeepsCall(t *testing.T) {
	n := indicatorNote{call: true, callName: "Telefon", callMedia: []string{"pcMic"}, screen: true}
	n.screen = false
	if !n.active() || n.text() != "● Mikrofon açık — Telefon" {
		t.Error(n.text())
	}
}
