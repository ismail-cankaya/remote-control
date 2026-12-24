//go:build windows

package authz

import (
	"strings"
	"testing"

	"golang.org/x/sys/windows"
)

// Yalnız okuma: bu sürecin oturumundaki kullanıcı. LogonUserW çağrılmaz.
func TestConsoleUserOfOwnSession(t *testing.T) {
	var sid uint32
	if err := windows.ProcessIdToSessionId(windows.GetCurrentProcessId(), &sid); err != nil {
		t.Fatal(err)
	}
	u, err := ConsoleUser(sid)
	if err != nil {
		t.Skipf("oturum kullanıcısı okunamadı: %v", err)
	}
	if !strings.Contains(u, `\`) || strings.HasSuffix(u, `\`) {
		t.Fatalf("biçim = %q", u)
	}
}

// Yalnız okuma: bu sürecin belirteci.
func TestIsAdminToken(t *testing.T) {
	tok, err := windows.OpenCurrentProcessToken()
	if err != nil {
		t.Fatal(err)
	}
	defer tok.Close()
	if _, err := isAdminToken(tok); err != nil {
		t.Fatal(err)
	}
}
