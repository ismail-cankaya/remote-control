//go:build windows

package screen

import (
	"errors"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	modAdvapi32                     = windows.NewLazySystemDLL("advapi32.dll")
	modWtsapi32                     = windows.NewLazySystemDLL("wtsapi32.dll")
	procLogonUserW                  = modAdvapi32.NewProc("LogonUserW")
	procWTSQuerySessionInformationW = modWtsapi32.NewProc("WTSQuerySessionInformationW")
	procWTSFreeMemory               = modWtsapi32.NewProc("WTSFreeMemory")
)

const (
	logon32LogonInteractive = 2
	logon32ProviderDefault  = 0
	wtsUserName             = 5
	wtsDomainName           = 7
)

// LogonVerifier, parolayı LogonUserW (etkileşimli oturum, varsayılan sağlayıcı) ile doğrular;
// başarıda belirteç hemen kapatılır. Parola hata metnine girmez.
type LogonVerifier struct{}

// Verify domainUser ("ALAN\kullanıcı" ya da "kullanıcı") için parolayı denetler.
func (LogonVerifier) Verify(domainUser, password string) error {
	domain, user := ".", domainUser
	if i := strings.IndexByte(domainUser, '\\'); i >= 0 {
		domain, user = domainUser[:i], domainUser[i+1:]
	}
	u, err := windows.UTF16PtrFromString(user)
	if err != nil {
		return err
	}
	d, err := windows.UTF16PtrFromString(domain)
	if err != nil {
		return err
	}
	p, err := windows.UTF16FromString(password)
	if err != nil {
		return errors.New("LogonUserW: geçersiz parola dizgisi")
	}
	defer func() { // parolanın UTF-16 kopyasını sil
		for i := range p {
			p[i] = 0
		}
	}()
	var tok windows.Handle
	r, _, callErr := procLogonUserW.Call(uintptr(unsafe.Pointer(u)), uintptr(unsafe.Pointer(d)), uintptr(unsafe.Pointer(&p[0])),
		logon32LogonInteractive, logon32ProviderDefault, uintptr(unsafe.Pointer(&tok)))
	if r == 0 {
		return errors.New("LogonUserW: " + callErr.Error())
	}
	windows.CloseHandle(tok)
	return nil
}

func wtsString(sessionID uint32, class uint32) (string, error) {
	var buf *uint16
	var n uint32
	r, _, err := procWTSQuerySessionInformationW.Call(0, uintptr(sessionID), uintptr(class), uintptr(unsafe.Pointer(&buf)), uintptr(unsafe.Pointer(&n)))
	if r == 0 {
		return "", err
	}
	defer procWTSFreeMemory.Call(uintptr(unsafe.Pointer(buf)))
	return windows.UTF16PtrToString(buf), nil
}

// ConsoleUser, oturumdaki kullanıcıyı "ALAN\kullanıcı" olarak döner; kullanıcı yoksa ErrNoSession.
func ConsoleUser(sessionID uint32) (string, error) {
	user, err := wtsString(sessionID, wtsUserName)
	if err != nil {
		return "", err
	}
	if user == "" {
		return "", ErrNoSession
	}
	domain, err := wtsString(sessionID, wtsDomainName)
	if err != nil || domain == "" {
		return user, nil
	}
	return domain + `\` + user, nil
}
