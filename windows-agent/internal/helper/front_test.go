package helper

import (
	"slices"
	"testing"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/winlist"
)

var (
	chrome = winlist.FileInfo{Company: "Google LLC", Product: "Google Chrome", Original: "chrome.exe", Description: "Google Chrome"}
	word   = winlist.FileInfo{Company: "Microsoft", Product: "Office", Original: "WinWord.exe", Description: "Microsoft Word"}
	excel  = winlist.FileInfo{Company: "Microsoft", Product: "Office", Original: "Excel.exe", Description: "Microsoft Excel"}
)

const chromeKey = "file:google llc|google chrome|chrome.exe"

func infoOf(m map[string]winlist.FileInfo) func(string) winlist.FileInfo {
	return func(exe string) winlist.FileInfo { return m[exe] }
}

func TestFrontApp(t *testing.T) {
	info := infoOf(map[string]winlist.FileInfo{
		`C:\Chrome\chrome.exe`: chrome, `D:\kopya\odev.exe`: chrome, `C:\Steam\Oyun\bin\game.exe`: {Original: "game.exe"},
	})
	match := func(aumid, exe string) ([]string, string) {
		switch {
		case aumid == "Chrome._crx_yt":
			return []string{"start:Chrome._crx_yt", "start:Chrome"}, "YouTube"
		case aumid == "Chrome":
			return []string{"start:Chrome"}, "Chrome"
		case exe == `C:\Steam\Oyun\bin\game.exe`:
			return []string{"steam:42"}, "Oyun"
		case exe == `C:\Chrome\chrome.exe`: // iki kısayol: ad belirsiz
			return []string{"start:Chrome", "start:Ders"}, ""
		case aumid == "Paket!App":
			return []string{"start:Paket!App"}, "Hesap Makinesi"
		}
		return nil, ""
	}
	for name, c := range map[string]struct {
		f    winlist.Front
		keys []string
		app  string
	}{
		"menüdeki":              {winlist.Front{AUMID: "Chrome", Exe: `C:\Chrome\chrome.exe`}, []string{"start:Chrome", chromeKey}, "Chrome"},
		"adı değişmiş kopya":    {winlist.Front{Exe: `D:\kopya\odev.exe`}, []string{chromeKey}, "Google Chrome"},
		"uydurma kimlik":        {winlist.Front{AUMID: "Ders", Exe: `D:\kopya\odev.exe`}, []string{chromeKey}, "Google Chrome"},
		"iki kısayol":           {winlist.Front{Exe: `C:\Chrome\chrome.exe`}, []string{chromeKey, "start:Chrome", "start:Ders"}, "Google Chrome"},
		"tarayıcı uygulaması":   {winlist.Front{AUMID: "Chrome._crx_yt", Exe: `C:\Chrome\chrome.exe`}, []string{"start:Chrome._crx_yt", chromeKey, "start:Chrome"}, "YouTube"},
		"oyun":                  {winlist.Front{Exe: `C:\Steam\Oyun\bin\game.exe`}, []string{"steam:42", "file:||game.exe"}, "Oyun"},
		"mağaza":                {winlist.Front{Package: "Paket!App", AUMID: "Paket!App"}, []string{"start:Paket!App"}, "Hesap Makinesi"},
		"listede olmayan paket": {winlist.Front{Package: "Baska!App", AUMID: "Chrome"}, []string{"start:Baska!App"}, "Baska!App"},
		"bilgisiz dosya":        {winlist.Front{Exe: `D:\Oyunlar\Retro.EXE`}, []string{"exe:retro.exe"}, "Retro"},
	} {
		got, ok := frontApp(c.f, match, info)
		if !ok || !slices.Equal(got.Keys, c.keys) || got.Name != c.app {
			t.Errorf("%s: %v %q", name, got.Keys, got.Name)
		}
	}
	if _, ok := frontApp(winlist.Front{AUMID: "yabancı"}, match, info); ok {
		t.Error("tanınmayan pencere uygulama sayıldı")
	}
	if word.Key() == excel.Key() || (winlist.FileInfo{Company: "X", Product: "Y"}).Key() != "" {
		t.Error("aynı ürünün programları ayrılmıyor ya da eksik bilgiden kimlik çıktı")
	}
}

func TestListedApp(t *testing.T) {
	info := infoOf(map[string]winlist.FileInfo{`C:\Chrome\chrome.exe`: chrome})
	for _, c := range []struct {
		a    apps.App
		keys []string
	}{
		{apps.App{ID: "start:Chrome", Name: "Chrome", Target: `C:\Chrome\chrome.exe`}, []string{"start:Chrome", chromeKey}},
		{apps.App{ID: "steam:42", Name: "Oyun"}, []string{"steam:42"}},
		{apps.App{ID: "start:x", Name: "X", Target: `C:\x\X.exe`}, []string{"start:x", "exe:x.exe"}},
	} {
		if got := listedApp(c.a, info); !slices.Equal(got.Keys, c.keys) || got.Name != c.a.Name {
			t.Errorf("%s → %v %q", c.a.ID, got.Keys, got.Name)
		}
	}
}

func TestSystemFile(t *testing.T) {
	const win, self = `C:\Windows`, `C:\Program Files\Remote Control`
	for exe, want := range map[string]bool{
		`C:\Windows\explorer.exe`:                                    true,
		`c:\windows\System32\notepad.exe`:                            true,
		`C:\Windows\ImmersiveControlPanel\SystemSettings.exe`:        true,
		`C:\Windows\SystemApps\ShellExperienceHost\x.exe`:            true,
		`C:\Program Files\Remote Control\app\remote_control.exe`:     true,
		`C:\Windows\Temp\oyun.exe`:                                   false,
		`C:\Windows\System32\spool\drivers\color\oyun.exe`:           false,
		`C:\Windows\System32\..\Temp\oyun.exe`:                       false,
		`C:\Windows2\System32\oyun.exe`:                              false,
		`C:\Program Files\Remote Control Oyun\oyun.exe`:              false,
		`C:\Program Files\WindowsApps\Microsoft.Calculator\Calc.exe`: false,
		`C:\Users\cocuk\Windows\System32\oyun.exe`:                   false,
		``: false,
	} {
		if got := systemFile(exe, win, self); got != want {
			t.Errorf("%s: %v", exe, got)
		}
	}
}
