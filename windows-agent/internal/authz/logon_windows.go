//go:build windows

package authz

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
	tok, err := logon(domainUser, password)
	if err != nil {
		return err
	}
	tok.Close()
	return nil
}

// AdminLogon bir Windows yönetici hesabını doğrular.
type AdminLogon struct {
	// Allowed: hesabın kendisinde süre sınırı yok; nil → hepsi.
	Allowed func(sid string) bool
}

// VerifyAdmin parola doğru ama hesap yönetici değilse ya da kendisi sınırlıysa ErrNotAdmin döner.
func (v AdminLogon) VerifyAdmin(account, password string) (string, error) {
	sid, err := LogonAdmin(account, password)
	if err == nil && v.Allowed != nil && !v.Allowed(sid) {
		return "", ErrNotAdmin
	}
	return sid, err
}

// LogonAdmin bir Windows yönetici hesabının parolasını doğrular ve SID'ini döner. Hesap yönetici
// değilse ErrNotAdmin, parolası yoksa ErrBlank.
func LogonAdmin(account, password string) (sid string, err error) {
	tok, err := logon(account, password)
	if err != nil {
		return "", err
	}
	defer tok.Close()
	if password == "" {
		return "", ErrBlank
	}
	ok, err := isAdminToken(tok)
	if err != nil {
		return "", err
	}
	if !ok {
		return "", ErrNotAdmin
	}
	u, err := tok.GetTokenUser()
	if err != nil {
		return "", err
	}
	return u.User.Sid.String(), nil
}

// isAdminToken: belirteç Yöneticiler grubunda; UAC'nin "yalnız reddet" işaretlediği üyelik de sayılır.
func isAdminToken(tok windows.Token) (bool, error) {
	admins, err := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	if err != nil {
		return false, err
	}
	groups, err := tok.GetTokenGroups()
	if err != nil {
		return false, err
	}
	for _, g := range groups.AllGroups() {
		if g.Sid.Equals(admins) {
			return true, nil
		}
	}
	return false, nil
}

func logon(domainUser, password string) (windows.Token, error) {
	domain, user := ".", domainUser
	if i := strings.IndexByte(domainUser, '\\'); i >= 0 {
		domain, user = domainUser[:i], domainUser[i+1:]
	}
	u, err := windows.UTF16PtrFromString(user)
	if err != nil {
		return 0, err
	}
	d, err := windows.UTF16PtrFromString(domain)
	if err != nil {
		return 0, err
	}
	p, err := windows.UTF16FromString(password)
	if err != nil {
		return 0, errors.New("LogonUserW: geçersiz parola dizgisi")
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
		// Windows boş parolayı yalnız ekrandan kabul eder.
		if password == "" && errors.Is(callErr, windows.ERROR_ACCOUNT_RESTRICTION) {
			return 0, ErrBlank
		}
		return 0, errors.New("LogonUserW: " + callErr.Error())
	}
	return windows.Token(tok), nil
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
