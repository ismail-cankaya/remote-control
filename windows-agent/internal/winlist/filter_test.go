package winlist

import (
	"errors"
	"path/filepath"
	"strings"
	"testing"
)

type fakeSys struct {
	wins  []Raw
	calls []string
	err   error
}

func (f *fakeSys) Windows() ([]Raw, error) { return f.wins, f.err }
func (f *fakeSys) Owner(h uintptr) (uint32, uint64, bool) {
	for _, w := range f.wins {
		if w.HWND == h {
			return w.PID, w.Start, true
		}
	}
	return 0, 0, false
}
func (f *fakeSys) Activate(uintptr) error { f.calls = append(f.calls, "activate"); return f.err }
func (f *fakeSys) Close(uintptr) error    { f.calls = append(f.calls, "close"); return f.err }
func (f *fakeSys) Description(exe string) string {
	if strings.HasSuffix(exe, "word.exe") {
		return "Microsoft Word "
	}
	return ""
}

func noApp(string, string) (string, string, bool) { return "", "", false }

func TestOnTaskbar(t *testing.T) {
	base := Raw{Visible: true, Title: "Pencere"}
	mod := func(f func(*Raw)) Raw { w := base; f(&w); return w }
	for name, c := range map[string]struct {
		w    Raw
		want bool
	}{
		"normal":              {base, true},
		"küçültülmüş":         {mod(func(w *Raw) { w.Minimized = true }), true},
		"gizli":               {mod(func(w *Raw) { w.Visible = false }), false},
		"başka masaüstünde":   {mod(func(w *Raw) { w.Cloaked = true }), false},
		"başlıksız":           {mod(func(w *Raw) { w.Title = " " }), false},
		"araç penceresi":      {mod(func(w *Raw) { w.Tool = true }), false},
		"sahipli":             {mod(func(w *Raw) { w.Owned = true }), false},
		"etkinleşmeyen":       {mod(func(w *Raw) { w.NoActivate = true }), false},
		"sahipli ama görünür": {mod(func(w *Raw) { w.Owned, w.AppWindow = true, true }), true},
		"giriş paneli":        {mod(func(w *Raw) { w.Class = "Windows.UI.Core.CoreWindow" }), false},
		"masaüstü":            {mod(func(w *Raw) { w.Class = "Progman"; w.AppWindow = true }), false},
	} {
		if got := OnTaskbar(c.w); got != c.want {
			t.Errorf("%s = %v", name, got)
		}
	}
}

func TestList(t *testing.T) {
	exe := func(n string) string { return filepath.Join(t.TempDir(), n) }
	f := &fakeSys{wins: []Raw{
		{HWND: 16, PID: 2, Start: 255, Visible: true, Active: true, Title: "Belge\t1", Exe: exe("word.exe")},
		{HWND: 17, PID: 3, Visible: true, Title: "Oyun", AUMID: "oyun"},
		{HWND: 18, PID: 4, Visible: true, Title: "x", Exe: exe("araç.exe"), Minimized: true},
		{HWND: 19, PID: 5, Visible: true, Title: "Ayarlar", Exe: exe("ApplicationFrameHost.exe")},
		{HWND: 20, PID: 6, Title: "gizli"},
	}}
	m := &Manager{f, func(aumid, _ string) (string, string, bool) { return "start:oyun", "Oyunum", aumid == "oyun" }}
	l, err := m.List()
	if err != nil || len(l) != 4 {
		t.Fatalf("%v %v", l, err)
	}
	if l[0] != (Window{ID: "10-2-ff", Title: "Belge 1", App: "Microsoft Word", Active: true}) {
		t.Errorf("%+v", l[0])
	}
	if l[1].AppID != "start:oyun" || l[1].App != "Oyunum" {
		t.Errorf("%+v", l[1])
	}
	if l[2].App != "araç" || !l[2].Minimized || l[3].App != "" {
		t.Errorf("%+v %+v", l[2], l[3])
	}
}

func TestListSınırlar(t *testing.T) {
	f := &fakeSys{}
	for i := range 250 {
		f.wins = append(f.wins, Raw{HWND: uintptr(i + 1), PID: 1, Visible: true, Title: strings.Repeat("ş", 300)})
	}
	l, _ := (&Manager{f, noApp}).List()
	if len(l) != MaxWindows || len([]rune(l[0].Title)) != MaxTitleLen {
		t.Fatalf("%d pencere, %d harf", len(l), len([]rune(l[0].Title)))
	}
	if l, err := (&Manager{&fakeSys{}, noApp}).List(); err != nil || l == nil {
		t.Fatal("boş liste null olmamalı")
	}
}

func TestKimlikDenetimi(t *testing.T) {
	f := &fakeSys{wins: []Raw{{HWND: 16, PID: 2, Start: 255}}}
	m := &Manager{f, noApp}
	for _, bad := range []string{"", "10", "10-2", "10-2-ff-1", "zz-2-ff", "0-2-ff", "10-0-ff", "11-2-ff", "10-3-ff", "10-2-fe", "-10-2-ff"} {
		if err := m.Activate(bad); !errors.Is(err, ErrNotFound) {
			t.Errorf("Activate(%q) = %v", bad, err)
		}
		if err := m.Close(bad); !errors.Is(err, ErrNotFound) {
			t.Errorf("Close(%q) = %v", bad, err)
		}
	}
	if len(f.calls) != 0 {
		t.Fatalf("geçersiz kimlikle işlem: %v", f.calls)
	}
	if m.Activate("10-2-ff") != nil || m.Close("10-2-ff") != nil || strings.Join(f.calls, ",") != "activate,close" {
		t.Fatalf("%v", f.calls)
	}
}
