package secdir

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/sys/windows"
)

func currentUser(t *testing.T) *windows.SID {
	t.Helper()
	u, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		t.Fatal(err)
	}
	return u.User.Sid
}

// testOptions: test kendi klasörünü yönetebilsin diye geçerli kullanıcıya izin verir.
func testOptions(t *testing.T) Options {
	sid := currentUser(t)
	return Options{AllowedOwners: []*windows.SID{sid}, ExtraSDDL: "(A;OICI;FA;;;" + sid.String() + ")"}
}

func daclString(t *testing.T, path string) string {
	t.Helper()
	sd, err := windows.GetNamedSecurityInfo(path, windows.SE_FILE_OBJECT, windows.DACL_SECURITY_INFORMATION)
	if err != nil {
		t.Fatal(err)
	}
	return sd.String()
}

func TestEnsureCreatesProtectedDACL(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "RemoteControl")
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatal(err)
	}
	s := daclString(t, dir)
	for _, want := range []string{"D:P", "(A;OICI;FA;;;SY)", "(A;OICI;FA;;;BA)"} {
		if !strings.Contains(s, want) {
			t.Errorf("DACL %q, %q içermeli", s, want)
		}
	}
	if strings.Contains(s, ";ID;") || strings.Contains(s, "ID;") {
		t.Errorf("devralınmış ACE olmamalı: %q", s)
	}
	// İkinci çağrı (klasör var, sahibi izinli) da başarılı olmalı.
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatalf("ikinci Ensure: %v", err)
	}
}

func TestEnsureReappliesDACLOnExistingDir(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "var")
	if err := os.Mkdir(dir, 0o755); err != nil { // devralınmış, geniş izinli klasör
		t.Fatal(err)
	}
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatal(err)
	}
	if s := daclString(t, dir); !strings.HasPrefix(s, "D:P") {
		t.Fatalf("korumalı DACL uygulanmadı: %q", s)
	}
}

func TestEnsureRejectsJunction(t *testing.T) {
	base := t.TempDir()
	target := filepath.Join(base, "hedef")
	link := filepath.Join(base, "baglanti")
	if err := os.Mkdir(target, 0o755); err != nil {
		t.Fatal(err)
	}
	if out, err := exec.Command("cmd", "/c", "mklink", "/J", link, target).CombinedOutput(); err != nil {
		t.Fatalf("junction oluşturulamadı: %v %s", err, out)
	}
	if err := Ensure(link, testOptions(t)); !errors.Is(err, ErrUntrustedDir) {
		t.Fatalf("err = %v, want ErrUntrustedDir", err)
	}
}

func TestEnsureRejectsForeignOwner(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "yabanci")
	if err := os.Mkdir(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	system, _ := windows.CreateWellKnownSid(windows.WinLocalSystemSid)
	opt := Options{AllowedOwners: []*windows.SID{system}}
	if err := Ensure(dir, opt); !errors.Is(err, ErrUntrustedDir) {
		t.Fatalf("err = %v, want ErrUntrustedDir", err)
	}
}

func TestEnsureRejectsFile(t *testing.T) {
	f := filepath.Join(t.TempDir(), "dosya")
	if err := os.WriteFile(f, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := Ensure(f, testOptions(t)); !errors.Is(err, ErrUntrustedDir) {
		t.Fatalf("err = %v, want ErrUntrustedDir", err)
	}
}

func TestOpenAppendAppends(t *testing.T) {
	p := filepath.Join(t.TempDir(), "servis log Ğü.log")
	for _, line := range []string{"bir\n", "iki\n"} {
		f, err := OpenAppend(p)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := f.WriteString(line); err != nil {
			t.Fatal(err)
		}
		f.Close()
	}
	if b, _ := os.ReadFile(p); string(b) != "bir\niki\n" {
		t.Fatalf("içerik = %q", b)
	}
}

func TestOpenAppendRejectsSymlink(t *testing.T) {
	base := t.TempDir()
	target := filepath.Join(base, "hedef.txt")
	link := filepath.Join(base, "service.log")
	if err := os.WriteFile(target, []byte("korunan\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(target, link); err != nil {
		t.Skip("sembolik bağ oluşturulamadı: Geliştirici Modu kapalı")
	}
	if _, err := OpenAppend(link); !errors.Is(err, ErrUntrustedFile) {
		t.Fatalf("err = %v, want ErrUntrustedFile", err)
	}
	if b, _ := os.ReadFile(target); string(b) != "korunan\n" {
		t.Fatalf("hedef değişti: %q", b)
	}
}

func TestOpenAppendRejectsHardLink(t *testing.T) {
	base := t.TempDir()
	target := filepath.Join(base, "hedef.txt")
	link := filepath.Join(base, "service.log")
	if err := os.WriteFile(target, []byte("korunan\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.Link(target, link); err != nil {
		t.Fatal(err)
	}
	if _, err := OpenAppend(link); !errors.Is(err, ErrUntrustedFile) {
		t.Fatalf("err = %v, want ErrUntrustedFile", err)
	}
}

func TestWriteFileAtomicAppliesExtraACE(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "veri")
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatal(err)
	}
	p := filepath.Join(dir, "admin.token")
	for _, content := range []string{"ilk", "ikinci"} {
		if err := WriteFileAtomic(p, []byte(content), "(A;;FR;;;IU)"); err != nil {
			t.Fatal(err)
		}
		if b, _ := os.ReadFile(p); string(b) != content {
			t.Fatalf("içerik = %q, want %q", b, content)
		}
	}
	s := daclString(t, p)
	if !strings.Contains(s, "(A;;FR;;;IU)") {
		t.Fatalf("DACL %q, IU okuma ACE'si içermeli", s)
	}
	if !strings.Contains(s, "SY)") {
		t.Fatalf("DACL %q, devralınan SYSTEM ACE'sini içermeli", s)
	}
	entries, _ := os.ReadDir(dir)
	if len(entries) != 1 {
		t.Fatalf("geçici dosya kalmamalı: %v", entries)
	}
}

func TestWriteFileAtomicWithoutExtraACE(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "veri")
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatal(err)
	}
	p := filepath.Join(dir, "paired.json")
	if err := WriteFileAtomic(p, []byte("[]"), ""); err != nil {
		t.Fatal(err)
	}
	if s := daclString(t, p); strings.Contains(s, "IU") {
		t.Fatalf("beklenmeyen IU ACE'si: %q", s)
	}
}

// Var olan klasörün içine önceden bırakılmış yabancı sahipli dosya (örn. bilinen token
// özetli paired.json veya kendi anahtarıyla kimlik) güvenilmez sayılır.
func TestEnsureRejectsForeignOwnedChild(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "RemoteControl")
	if err := os.MkdirAll(filepath.Join(dir, "logs"), 0o755); err != nil {
		t.Fatal(err)
	}
	planted := filepath.Join(dir, "logs", "service.log")
	if err := os.WriteFile(planted, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	foreign, _ := windows.CreateWellKnownSid(windows.WinBuiltinUsersSid)
	orig := ownerOf
	t.Cleanup(func() { ownerOf = orig })
	ownerOf = func(p string) (*windows.SID, error) {
		if p == planted {
			return foreign, nil
		}
		return orig(p)
	}
	err := Ensure(dir, testOptions(t))
	if !errors.Is(err, ErrUntrustedDir) || !strings.Contains(err.Error(), "service.log") {
		t.Fatalf("err = %v, want ErrUntrustedDir (service.log)", err)
	}
}

func TestEnsureRejectsJunctionChild(t *testing.T) {
	base := t.TempDir()
	dir := filepath.Join(base, "RemoteControl")
	target := filepath.Join(base, "hedef")
	for _, d := range []string{dir, target} {
		if err := os.Mkdir(d, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	if out, err := exec.Command("cmd", "/c", "mklink", "/J", filepath.Join(dir, "logs"), target).CombinedOutput(); err != nil {
		t.Fatalf("junction oluşturulamadı: %v %s", err, out)
	}
	if err := Ensure(dir, testOptions(t)); !errors.Is(err, ErrUntrustedDir) {
		t.Fatalf("err = %v, want ErrUntrustedDir", err)
	}
}

func TestEnsureAcceptsOwnChildren(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "RemoteControl")
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatal(err)
	}
	if err := WriteFileAtomic(filepath.Join(dir, "paired.json"), []byte("{}"), ""); err != nil {
		t.Fatal(err)
	}
	if err := Ensure(dir, testOptions(t)); err != nil {
		t.Fatalf("kendi dosyalarıyla var olan klasör reddedildi: %v", err)
	}
}
