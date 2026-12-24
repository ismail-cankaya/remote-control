//go:build windows

package fsops

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/sys/windows"
)

// longTemp, 8.3 kısa adlardan arındırılmış geçici klasör döner (karşılaştırmalar
// GetFinalPathNameByHandle'ın uzun adlarıyla yapılır).
func longTemp(t *testing.T) string {
	t.Helper()
	d := t.TempDir()
	p, err := windows.UTF16PtrFromString(d)
	if err != nil {
		t.Fatal(err)
	}
	buf := make([]uint16, windows.MAX_LONG_PATH)
	n, err := windows.GetLongPathName(p, &buf[0], uint32(len(buf)))
	if err != nil || n == 0 {
		t.Fatal(err)
	}
	return windows.UTF16ToString(buf[:n])
}

func mkfile(t *testing.T, p, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func junction(t *testing.T, link, target string) {
	t.Helper()
	out, err := exec.Command("cmd", "/c", "mklink", "/J", link, target).CombinedOutput()
	if err != nil {
		t.Fatalf("junction oluşturulamadı: %v %s", err, out)
	}
}

func setHidden(t *testing.T, p string) {
	t.Helper()
	u, _ := windows.UTF16PtrFromString(p)
	if err := windows.SetFileAttributes(u, windows.FILE_ATTRIBUTE_HIDDEN); err != nil {
		t.Fatal(err)
	}
}

func TestResolveRejectsMalformed(t *testing.T) {
	root := longTemp(t)
	fs := New(Options{})
	for _, p := range []string{
		"",
		`göreli\yol`,
		`C:göreli`,
		`\kökten`,
		root + `\a\..\b`,
		`\\sunucu\paylaşım\a`,
		`\\?\C:\Windows`,
		`\\.\C:\Windows`,
		root + `\dosya.txt:gizli`,
		root + `\nokta.`,
		root + `\boşluk `,
		root + "\\nul\x00",
	} {
		if _, err := fs.Resolve(p, false); !errors.Is(err, ErrInvalidPath) {
			t.Errorf("Resolve(%q) = %v, want ErrInvalidPath", p, err)
		}
	}
}

func TestResolveForbiddenRoot(t *testing.T) {
	root := longTemp(t)
	secret := filepath.Join(root, "Gizli")
	mkfile(t, filepath.Join(secret, "alt", "anahtar.bin"), "x")
	mkfile(t, filepath.Join(root, "GizliDegil", "a.txt"), "x")
	fs := New(Options{Forbidden: []string{secret}})
	for _, p := range []string{
		secret,
		secret + `\`,
		strings.ToUpper(secret),
		filepath.Join(secret, "alt", "anahtar.bin"),
		strings.ReplaceAll(filepath.Join(secret, "alt"), `\`, `/`),
	} {
		if _, err := fs.Resolve(p, false); !errors.Is(err, ErrForbidden) {
			t.Errorf("Resolve(%q) = %v, want ErrForbidden", p, err)
		}
	}
	if _, err := fs.Resolve(filepath.Join(root, "GizliDegil", "a.txt"), false); err != nil {
		t.Errorf("ad öneki aynı olan klasör reddedildi: %v", err)
	}
	if _, err := fs.ResolveEntry(filepath.Join(secret, "yeni"), true); !errors.Is(err, ErrForbidden) {
		t.Errorf("yasak kökte yeni girdi: %v", err)
	}
}

func TestResolveForbiddenThroughJunction(t *testing.T) {
	root := longTemp(t)
	secret := filepath.Join(root, "Gizli")
	mkfile(t, filepath.Join(secret, "anahtar.bin"), "x")
	j := filepath.Join(root, "kisayol")
	junction(t, j, secret)
	fs := New(Options{Forbidden: []string{secret}})
	if _, err := fs.Resolve(filepath.Join(j, "anahtar.bin"), false); !errors.Is(err, ErrForbidden) {
		t.Errorf("junction üzerinden yasak köke erişildi: %v", err)
	}
	if _, err := fs.Resolve(j, false); !errors.Is(err, ErrForbidden) {
		t.Errorf("junction'ın içi listelenebilir: %v", err)
	}
	// Bağın kendisi (silme/yeniden adlandırma) yasak kökün dışında.
	if _, err := fs.ResolveEntry(j, true); err != nil {
		t.Errorf("bağın kendisi reddedildi: %v", err)
	}
}

func TestResolveForbiddenShortName(t *testing.T) {
	root := longTemp(t)
	secret := filepath.Join(root, "GizliKlasorUzunAd")
	mkfile(t, filepath.Join(secret, "a.txt"), "x")
	u, _ := windows.UTF16PtrFromString(secret)
	buf := make([]uint16, windows.MAX_LONG_PATH)
	n, err := windows.GetShortPathName(u, &buf[0], uint32(len(buf)))
	short := windows.UTF16ToString(buf[:n])
	if err != nil || strings.EqualFold(short, secret) {
		t.Skip("bu birimde 8.3 kısa adlar kapalı")
	}
	fs := New(Options{Forbidden: []string{secret}})
	if _, err := fs.ResolveEntry(short, true); !errors.Is(err, ErrForbidden) {
		t.Errorf("kısa adla yasak klasör: %v", err)
	}
	if _, err := fs.Resolve(short+`\a.txt`, false); !errors.Is(err, ErrForbidden) {
		t.Errorf("kısa adla yasak dosya: %v", err)
	}
}

func TestResolveReadOnlyRoot(t *testing.T) {
	root := longTemp(t)
	ro := filepath.Join(root, "Kurulum")
	mkfile(t, filepath.Join(ro, "rc-service.exe"), "x")
	fs := New(Options{ReadOnly: []string{ro}})
	if _, err := fs.Resolve(filepath.Join(ro, "rc-service.exe"), false); err != nil {
		t.Errorf("salt okunur kökte okuma reddedildi: %v", err)
	}
	if _, err := fs.ResolveEntry(filepath.Join(ro, "rc-service.exe"), true); !errors.Is(err, ErrForbidden) {
		t.Errorf("salt okunur kökte yazma: %v", err)
	}
}

func TestResolveAllowedOnly(t *testing.T) {
	root := longTemp(t)
	box := filepath.Join(root, "kutu")
	mkfile(t, filepath.Join(box, "a.txt"), "x")
	mkfile(t, filepath.Join(root, "dis.txt"), "x")
	fs := New(Options{Allowed: []string{box}})
	if _, err := fs.Resolve(filepath.Join(box, "a.txt"), false); err != nil {
		t.Errorf("izinli kök: %v", err)
	}
	if _, err := fs.Resolve(filepath.Join(root, "dis.txt"), false); !errors.Is(err, ErrForbidden) {
		t.Errorf("izinli kök dışı: %v", err)
	}
}

func TestListTypesAndHidden(t *testing.T) {
	root := longTemp(t)
	mkfile(t, filepath.Join(root, "a.txt"), "merhaba")
	mkfile(t, filepath.Join(root, "klasor", "x"), "")
	mkfile(t, filepath.Join(root, "gizli.txt"), "")
	setHidden(t, filepath.Join(root, "gizli.txt"))
	junction(t, filepath.Join(root, "bag"), filepath.Join(root, "klasor"))
	fs := New(Options{})

	l, err := fs.List(root, false)
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]Entry{}
	for _, e := range l.Entries {
		got[e.Name] = e
	}
	if _, ok := got["gizli.txt"]; ok {
		t.Error("gizli dosya showHidden=false iken listelendi")
	}
	if e := got["a.txt"]; e.Type != "file" || e.Size != 7 || e.Modified.IsZero() || e.LinkTarget != nil {
		t.Errorf("a.txt = %+v", e)
	}
	if e := got["klasor"]; e.Type != "dir" || e.Size != 0 {
		t.Errorf("klasor = %+v", e)
	}
	if e := got["bag"]; e.Type != "link" || e.LinkTarget == nil || *e.LinkTarget != "dir" {
		t.Errorf("bag = %+v", e)
	}
	if l.Path != root || l.Truncated {
		t.Errorf("listing = %q truncated=%v", l.Path, l.Truncated)
	}

	l, err = fs.List(root, true)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, e := range l.Entries {
		if e.Name == "gizli.txt" {
			found = e.Hidden
		}
	}
	if !found {
		t.Error("gizli dosya showHidden=true iken hidden=true ile gelmedi")
	}
}

func TestListTruncates(t *testing.T) {
	root := longTemp(t)
	for _, n := range []string{"a", "b", "c", "d", "e"} {
		mkfile(t, filepath.Join(root, n), "")
	}
	l, err := New(Options{MaxEntries: 3}).List(root, false)
	if err != nil {
		t.Fatal(err)
	}
	if len(l.Entries) != 3 || !l.Truncated {
		t.Errorf("girdi=%d truncated=%v", len(l.Entries), l.Truncated)
	}
}

func TestListNotFoundAndFile(t *testing.T) {
	root := longTemp(t)
	mkfile(t, filepath.Join(root, "a.txt"), "")
	fs := New(Options{})
	if _, err := fs.List(filepath.Join(root, "yok"), false); !errors.Is(err, ErrNotFound) {
		t.Errorf("olmayan klasör: %v", err)
	}
	if _, err := fs.List(filepath.Join(root, "a.txt"), false); !errors.Is(err, ErrInvalidPath) {
		t.Errorf("dosya listelendi: %v", err)
	}
}

func TestStat(t *testing.T) {
	root := longTemp(t)
	mkfile(t, filepath.Join(root, "a.txt"), "abc")
	e, err := New(Options{}).Stat(filepath.Join(root, "a.txt"))
	if err != nil || e.Name != "a.txt" || e.Size != 3 || e.Type != "file" {
		t.Errorf("Stat = %+v, %v", e, err)
	}
}

func TestMkdirExists(t *testing.T) {
	root := longTemp(t)
	fs := New(Options{})
	p := filepath.Join(root, "Yeni Klasör")
	if err := fs.Mkdir(p); err != nil {
		t.Fatal(err)
	}
	if fi, err := os.Stat(p); err != nil || !fi.IsDir() {
		t.Fatalf("klasör oluşmadı: %v", err)
	}
	if err := fs.Mkdir(p); !errors.Is(err, ErrExists) {
		t.Errorf("ikinci Mkdir = %v, want ErrExists", err)
	}
	if err := fs.Mkdir(filepath.Join(root, "yok", "alt")); !errors.Is(err, ErrNotFound) {
		t.Errorf("üst klasör yok = %v, want ErrNotFound", err)
	}
}

func TestRenameRejectsSeparator(t *testing.T) {
	root := longTemp(t)
	mkfile(t, filepath.Join(root, "a.txt"), "")
	fs := New(Options{})
	for _, n := range []string{"", ".", "..", `x\y`, "x/y", "x:y", "nokta.", "boşluk "} {
		if _, err := fs.Rename(filepath.Join(root, "a.txt"), n); !errors.Is(err, ErrInvalidPath) {
			t.Errorf("Rename(%q) = %v, want ErrInvalidPath", n, err)
		}
	}
	got, err := fs.Rename(filepath.Join(root, "a.txt"), "b.txt")
	if err != nil || got != filepath.Join(root, "b.txt") {
		t.Fatalf("Rename = %q, %v", got, err)
	}
	if _, err := os.Stat(got); err != nil {
		t.Error(err)
	}
}

func TestRenameExisting(t *testing.T) {
	root := longTemp(t)
	mkfile(t, filepath.Join(root, "a.txt"), "a")
	mkfile(t, filepath.Join(root, "b.txt"), "b")
	fs := New(Options{})
	if _, err := fs.Rename(filepath.Join(root, "a.txt"), "b.txt"); !errors.Is(err, ErrExists) {
		t.Errorf("üzerine yazdı: %v", err)
	}
	if b, _ := os.ReadFile(filepath.Join(root, "b.txt")); string(b) != "b" {
		t.Error("hedef değişti")
	}
	// Yalnız büyük/küçük harf değişimi aynı dosyadır, izinli.
	if _, err := fs.Rename(filepath.Join(root, "a.txt"), "A.txt"); err != nil {
		t.Errorf("harf değişimi: %v", err)
	}
	if _, err := fs.Rename(filepath.Join(root, "yok.txt"), "c.txt"); !errors.Is(err, ErrNotFound) {
		t.Errorf("olmayan kaynak: %v", err)
	}
}

func TestDeletePermanentDoesNotFollowJunction(t *testing.T) {
	root := longTemp(t)
	target := filepath.Join(root, "hedef")
	mkfile(t, filepath.Join(target, "onemli.txt"), "kalmalı")
	dir := filepath.Join(root, "silinecek")
	mkfile(t, filepath.Join(dir, "a.txt"), "")
	junction(t, filepath.Join(dir, "bag"), target)
	junction(t, filepath.Join(root, "ustbag"), target)
	fs := New(Options{})

	if err := fs.DeletePermanent(dir); err != nil {
		t.Fatal(err)
	}
	if err := fs.DeletePermanent(filepath.Join(root, "ustbag")); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(dir); !os.IsNotExist(err) {
		t.Error("klasör silinmedi")
	}
	if _, err := os.Lstat(filepath.Join(root, "ustbag")); !os.IsNotExist(err) {
		t.Error("bağ silinmedi")
	}
	if b, err := os.ReadFile(filepath.Join(target, "onemli.txt")); err != nil || string(b) != "kalmalı" {
		t.Errorf("bağın hedefi silindi: %v", err)
	}
}

func TestDeletePermanentRecursive(t *testing.T) {
	root := longTemp(t)
	dir := filepath.Join(root, "agac")
	mkfile(t, filepath.Join(dir, "a", "b", "c.txt"), "")
	mkfile(t, filepath.Join(dir, "salt.txt"), "")
	u, _ := windows.UTF16PtrFromString(filepath.Join(dir, "salt.txt"))
	windows.SetFileAttributes(u, windows.FILE_ATTRIBUTE_READONLY)
	fs := New(Options{})
	if err := fs.DeletePermanent(dir); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(dir); !os.IsNotExist(err) {
		t.Error("ağaç silinmedi")
	}
	if err := fs.DeletePermanent(dir); !errors.Is(err, ErrNotFound) {
		t.Errorf("olmayan: %v", err)
	}
}

func TestRootsIncludesSystemDrive(t *testing.T) {
	prof := longTemp(t)
	if err := os.MkdirAll(filepath.Join(prof, "Desktop"), 0o755); err != nil {
		t.Fatal(err)
	}
	fs := New(Options{ProfileDir: func() (string, bool) { return prof, true }})
	roots, err := fs.Roots()
	if err != nil {
		t.Fatal(err)
	}
	sys := os.Getenv("SystemDrive") + `\`
	var drive, desktop, documents bool
	for _, r := range roots {
		switch {
		case r.Kind == "drive" && strings.EqualFold(r.Path, sys):
			drive = r.TotalBytes != nil && *r.TotalBytes > 0
		case r.Kind == "desktop" && r.Path == filepath.Join(prof, "Desktop"):
			desktop = r.Label == "Masaüstü"
		case r.Kind == "documents":
			documents = true
		}
	}
	if !drive || !desktop {
		t.Errorf("roots = %+v", roots)
	}
	if documents {
		t.Error("olmayan Belgeler klasörü kısayol olarak eklendi")
	}
}

// Korunan klasör, onu içeren klasör üzerinden de silinemez ve yolu değiştirilemez.
func TestRemoveAboveProtected(t *testing.T) {
	for _, kind := range []string{"yasak", "salt okunur"} {
		root := longTemp(t)
		top := filepath.Join(root, "Ust")
		guarded := filepath.Join(top, "Orta", "Ajan")
		key := filepath.Join(guarded, "identity.key")
		free := filepath.Join(top, "Serbest")
		for _, d := range []string{guarded, free} {
			if err := os.MkdirAll(d, 0o755); err != nil {
				t.Fatal(err)
			}
		}
		if err := os.WriteFile(key, []byte("x"), 0o644); err != nil {
			t.Fatal(err)
		}
		o := Options{Forbidden: []string{guarded}}
		if kind == "salt okunur" {
			o = Options{ReadOnly: []string{guarded}}
		}
		fs := New(o)
		for _, p := range []string{guarded, filepath.Dir(guarded), top, strings.ToUpper(top)} {
			if err := fs.DeletePermanent(p); !errors.Is(err, ErrForbidden) {
				t.Errorf("%s: DeletePermanent(%q) = %v", kind, p, err)
			}
			if _, err := fs.Rename(p, "Baska"); !errors.Is(err, ErrForbidden) {
				t.Errorf("%s: Rename(%q) = %v", kind, p, err)
			}
			if _, err := fs.ResolveRemove(p); !errors.Is(err, ErrForbidden) {
				t.Errorf("%s: ResolveRemove(%q) = %v", kind, p, err)
			}
		}
		if _, err := os.Stat(key); err != nil {
			t.Fatalf("%s: korunan dosya gitti: %v", kind, err)
		}
		if _, err := fs.Rename(free, "Serbest2"); err != nil {
			t.Errorf("%s: komşu klasörün adı değişmedi: %v", kind, err)
		}
		if err := fs.DeletePermanent(filepath.Join(top, "Serbest2")); err != nil {
			t.Errorf("%s: komşu klasör silinmedi: %v", kind, err)
		}
	}
}

func TestNameLimitIsUTF16(t *testing.T) {
	for n, want := range map[string]bool{
		strings.Repeat("ş", 251) + ".txt": true,  // 255 birim, 506 bayt
		strings.Repeat("ş", 252) + ".txt": false, // 256 birim
		strings.Repeat("😀", 127) + "a":    true,  // vekil çift iki birimdir
		strings.Repeat("😀", 128):          false,
		strings.Repeat("a", 255):          true,
		strings.Repeat("a", 256):          false,
	} {
		if got := validName(n); got != want {
			t.Errorf("validName(%d bayt) = %v", len(n), got)
		}
	}
}
