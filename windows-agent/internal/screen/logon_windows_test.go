//go:build windows

package screen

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
