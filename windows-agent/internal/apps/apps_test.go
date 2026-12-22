package apps

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func write(t *testing.T, name, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(name), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(name, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func names(list []App) string {
	var n []string
	for _, a := range list {
		n = append(n, a.Name)
	}
	return strings.Join(n, "|")
}

func manifest(id, name, flags string) string {
	return fmt.Sprintf("\"AppState\"\n{\n\t\"appid\"\t\t\"%s\"\n\t\"name\"\t\t\"%s\"\n\t\"StateFlags\"\t\t\"%s\"\n\t\"installdir\"\t\t\"Oyun %s\"\n\t\"UserConfig\"\n\t{\n\t\t\"language\"\t\t\"turkish\"\n\t}\n}\n", id, name, flags, id)
}

func TestSteam(t *testing.T) {
	root, lib2 := t.TempDir(), filepath.Join(t.TempDir(), "Oyunlar [SSD]")
	esc := strings.ReplaceAll(lib2, `\`, `\\`)
	write(t, filepath.Join(root, "steamapps", "libraryfolders.vdf"),
		"\"libraryfolders\"\n{\n\"contentstatsid\" \"-5\"\n\"0\"{\"path\" \""+strings.ReplaceAll(root, `\`, `\\`)+"\"}\n\"1\"{\"path\" \""+esc+"\" \"apps\"{\"570\" \"1\"}}\n\"2\"{\"path\" \"goreli/yol\"}\n}")
	sa := func(lib, id, body string) { write(t, filepath.Join(lib, "steamapps", "appmanifest_"+id+".acf"), body) }
	sa(root, "570", manifest("570", `Dota \"2\"`, "4"))
	sa(root, "10", manifest("10", "Yarım", "1026"))
	sa(root, "228980", manifest("228980", "Steamworks Common Redistributables", "4"))
	sa(root, "11", manifest("11", "Proton 9.0", "4"))
	sa(root, "12", `"AppState" { "appid" "12`)
	sa(root, "13", manifest("13/../x", "Kötü kimlik", "4"))
	sa(root, "14", manifest("14", strings.Repeat("a", maxFileBytes), "4"))
	sa(lib2, "730", manifest("730", "Counter-Strike 2", "6"))

	list, err := Steam{Root: func() string { return root }}.List(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if got := names(list); got != `Dota "2"|Counter-Strike 2` {
		t.Fatalf("liste = %s", got)
	}
	a := list[1]
	if a.ID != "steam:730" || a.Open != "steam://rungameid/730" || a.Dir != filepath.Join(lib2, "steamapps", "common", "Oyun 730") {
		t.Fatalf("kayıt = %+v", a)
	}
}

func TestSteamYok(t *testing.T) {
	for _, root := range []string{"", t.TempDir()} {
		list, err := Steam{Root: func() string { return root }}.List(context.Background())
		if err != nil || len(list) != 0 {
			t.Fatalf("%q: %v %v", root, list, err)
		}
	}
}

func TestVDFBozuk(t *testing.T) {
	for _, s := range []string{`{`, `}`, `"a"`, `"a" {`, `"a" "b`, `"a" "b\`, `a b`, strings.Repeat(`"a"{`, 40)} {
		if _, err := parseVDF([]byte(s)); err == nil {
			t.Errorf("%q hata vermeliydi", s)
		}
	}
	v, err := parseVDF([]byte("\uFEFF// yorum\n\"A\" { \"B\" \"c\\\\d\" }"))
	if err != nil || v.child("a").str("b") != `c\d` {
		t.Fatalf("%+v %v", v, err)
	}
}

func TestEpic(t *testing.T) {
	dir, install := t.TempDir(), t.TempDir()
	loc := strings.ReplaceAll(install, `\`, `\\`)
	write(t, filepath.Join(dir, "a.item"), `{"DisplayName":"Fortnite","AppName":"Fort nite","MainGameAppName":"Fort nite","CatalogNamespace":"fn","CatalogItemId":"4fe7","InstallLocation":"`+loc+`","LaunchExecutable":"Bin/F.exe","AppCategories":["public","games"],"bIsIncompleteInstall":false}`)
	write(t, filepath.Join(dir, "b.item"), `{"DisplayName":"Ek","AppName":"dlc","MainGameAppName":"Fort nite","LaunchExecutable":"x.exe"}`)
	write(t, filepath.Join(dir, "c.item"), `{"DisplayName":"Eklenti","AppName":"add","LaunchExecutable":"x.exe","AppCategories":["addons"]}`)
	write(t, filepath.Join(dir, "d.item"), `{"DisplayName":"Yarım","AppName":"y","LaunchExecutable":"x.exe","bIsIncompleteInstall":true}`)
	write(t, filepath.Join(dir, "e.item"), `{"DisplayName":"Adsız kimlik","LaunchExecutable":"x.exe"}`)
	write(t, filepath.Join(dir, "f.item"), `{bozuk`)
	write(t, filepath.Join(dir, "g.item"), `{"DisplayName":"Kısa","AppName":"k&x","LaunchExecutable":"../../x.exe","InstallLocation":"goreli"}`)
	list, err := Epic{Dir: dir}.List(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if got := names(list); got != "Fortnite|Kısa" {
		t.Fatalf("liste = %s", got)
	}
	f := list[0]
	if f.ID != "epic:Fort nite" || f.Open != "com.epicgames.launcher://apps/fn%3A4fe7%3AFort%20nite?action=launch&silent=true" {
		t.Fatalf("kayıt = %+v", f)
	}
	if f.Target != filepath.Join(install, "Bin", "F.exe") {
		t.Fatalf("hedef = %s", f.Target)
	}
	if k := list[1]; strings.Contains(k.Open, "k&x") || k.Target != "" {
		t.Fatalf("kaçışsız ad ya da klasör dışı yol: %+v", k)
	}
	if list, err := (Epic{Dir: filepath.Join(dir, "yok")}).List(context.Background()); err != nil || len(list) != 0 {
		t.Fatalf("klasör yok: %v %v", list, err)
	}
}

func start(id, name, target string) App {
	return App{ID: "start:" + id, Name: name, Source: SourceStart, Target: target}
}

func TestMerge(t *testing.T) {
	store := []App{{ID: "steam:1", Name: "ARK™: Survival", Source: SourceSteam}}
	menu := []App{
		start("z", "zoom", ""),
		start("ark", "Ark: survival", ""),
		start("calc!App", "Hesap  Makinesi\n", ""),
		start("calc!App", "Yine", ""),
		start("c1", "Chrome", `C:\c.exe`), start("c2", "chrome", `c:\C.EXE`), start("c3", "Chrome", `C:\baska.exe`),
		start("u1", "Uninstall Foo", ""), start("u2", "Foo'yu Kaldır", ""), start("u3", "Foo", `C:\foo\unins000.exe`),
		start("d1", "Foo belgesi", `C:\foo\oku.PDF`), start("d2", "Foo Help", ""), start("h", "Foo sitesi", ""),
		start("https://foo.com/", "Foo web", ""),
		start("help_1!App", "Get Help", ""),
		start("", "", ""), start(strings.Repeat("x", 600), "Uzun kimlik", ""),
	}
	got := names(Merge(store, menu))
	want := "ARK™: Survival|Chrome|Chrome|Foo sitesi|Get Help|Hesap Makinesi|zoom"
	if got != want {
		t.Fatalf("\n got %s\nwant %s", got, want)
	}
}

func TestMergeSınırlar(t *testing.T) {
	var many []App
	for i := range MaxApps + 50 {
		many = append(many, start(fmt.Sprint(i), fmt.Sprintf("Uygulama %05d", i), ""))
	}
	if n := len(Merge(many)); n != MaxApps {
		t.Fatalf("sayı = %d", n)
	}
	for i := range many {
		many[i].ID = fmt.Sprintf("start:%05d%s", i, strings.Repeat("&", 480))
	}
	out := Merge(many)
	if len(out) == 0 || len(out) >= MaxApps {
		t.Fatalf("boyut sınırı uygulanmadı: %d", len(out))
	}
	if r := []rune(Merge([]App{start("a", strings.Repeat("ş", 400), "")})[0].Name); len(r) != MaxNameLen {
		t.Fatalf("ad = %d", len(r))
	}
}

type fnSource func(ctx context.Context) ([]App, error)

func (f fnSource) List(ctx context.Context) ([]App, error) { return f(ctx) }

func quiet() *slog.Logger { return slog.New(slog.NewTextHandler(io.Discard, nil)) }

func waitReady(t *testing.T, c *Catalog) []App {
	t.Helper()
	for range 500 {
		if l, ok := c.List(false); ok {
			return l
		}
		time.Sleep(2 * time.Millisecond)
	}
	t.Fatal("tarama bitmedi")
	return nil
}

func TestCatalog(t *testing.T) {
	var scans atomic.Int32
	gate := make(chan struct{})
	c := NewCatalog(quiet(),
		Named("a", fnSource(func(context.Context) ([]App, error) {
			scans.Add(1)
			<-gate
			return []App{start("a", "A", "")}, nil
		})),
		Named("b", fnSource(func(context.Context) ([]App, error) { return nil, errors.New("bozuk") })),
	)
	if c.Scanned() {
		t.Fatal("taranmadan hazır")
	}
	for range 5 {
		if l, ready := c.List(true); ready || len(l) != 0 {
			t.Fatal("tarama sürerken hazır")
		}
	}
	gate <- struct{}{}
	if got := names(waitReady(t, c)); got != "A" || scans.Load() != 1 {
		t.Fatalf("%s, %d tarama", got, scans.Load())
	}
	// Yenileme: eski liste görünür kalır.
	if l, ready := c.List(true); ready || len(l) != 1 {
		t.Fatal("yenilemede eski liste kalmalı")
	}
	gate <- struct{}{}
	waitReady(t, c)
	// Eskiyen liste kendiliğinden yenilenir.
	c.mu.Lock()
	c.now = func() time.Time { return time.Now().Add(maxAge + time.Minute) }
	c.mu.Unlock()
	if _, ready := c.List(false); ready {
		t.Fatal("eski liste yenilenmedi")
	}
	close(gate)
	waitReady(t, c)
	if _, ok := c.Get("start:a"); !ok {
		t.Fatal("kayıt bulunamadı")
	}
	if _, ok := c.Get("start:b"); ok {
		t.Fatal("olmayan kayıt bulundu")
	}
}

func TestTakılanKaynak(t *testing.T) {
	gate := make(chan struct{})
	defer close(gate)
	s := Named("x", fnSource(func(context.Context) ([]App, error) { <-gate; return nil, nil }))
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Millisecond)
	defer cancel()
	if _, err := s.list(ctx); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatal(err)
	}
	if _, err := s.list(context.Background()); !errors.Is(err, errSourceBusy) {
		t.Fatal(err)
	}
}

func TestForWindow(t *testing.T) {
	d := t.TempDir()
	c := NewCatalog(quiet())
	c.apps = []App{
		start("Microsoft.Calc!App", "Hesap", ""),
		start("n", "Not", filepath.Join(d, "not.exe")),
		start("p1", "Komut 1", filepath.Join(d, "cmd.exe")), start("p2", "Komut 2", filepath.Join(d, "cmd.exe")),
		{ID: "steam:5", Name: "Oyun", Source: SourceSteam, Dir: filepath.Join(d, "Oyun")},
	}
	for _, x := range []struct{ aumid, exe, want string }{
		{"microsoft.calc!app", "", "Hesap"},
		{"", filepath.Join(d, "NOT.exe"), "Not"},
		{"bilinmeyen", filepath.Join(d, "not.exe"), "Not"},
		{"", filepath.Join(d, "cmd.exe"), ""},
		{"", filepath.Join(d, "Oyun", "bin", "o.exe"), "Oyun"},
		{"", filepath.Join(d, "Oyun2", "o.exe"), ""},
		{"", "", ""},
	} {
		a, ok := c.ForWindow(x.aumid, x.exe)
		if ok != (x.want != "") || ok && a.Name != x.want {
			t.Errorf("%+v → %v %v", x, a.Name, ok)
		}
	}
}

func TestOkunamayanKaynakSonListesiniKorur(t *testing.T) {
	fail := false
	c := NewCatalog(quiet(), Named("a", fnSource(func(context.Context) ([]App, error) {
		if fail {
			return nil, errors.New("geçici")
		}
		return []App{start("a", "A", "")}, nil
	})))
	c.List(false)
	waitReady(t, c)
	fail = true
	c.List(true)
	if got := names(waitReady(t, c)); got != "A" {
		t.Fatalf("liste = %q", got)
	}
}
