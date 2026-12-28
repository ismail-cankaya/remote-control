//go:build windows

package parent

import (
	"fmt"
	"slices"
	"unsafe"

	"golang.org/x/sys/windows"
)

var procNetLocalGroupGetMembers = windows.NewLazySystemDLL("netapi32.dll").NewProc("NetLocalGroupGetMembers")

func accountName(sid *windows.SID) string {
	name, domain, _, err := sid.LookupAccount("")
	if err != nil {
		return ""
	}
	return domain + `\` + name
}

const (
	netMaxPreferred = 0xFFFFFFFF
	filterNormal    = 2
	ufDisabled      = 0x2
)

type userInfo20 struct {
	name, fullName, comment *uint16
	flags, id               uint32
}

type memberInfo1 struct {
	sid   *windows.SID
	usage uint32
	name  *uint16
}

// admins, Yöneticiler grubunun kullanıcı üyeleridir.
func admins() (map[string]bool, error) {
	group, err := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	if err != nil {
		return nil, err
	}
	name, _, _, err := group.LookupAccount("") // adı Windows'un diline göre değişir
	if err != nil {
		return nil, err
	}
	g, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return nil, err
	}
	var buf *byte
	var n, total uint32
	r, _, _ := procNetLocalGroupGetMembers.Call(0, uintptr(unsafe.Pointer(g)), 1, uintptr(unsafe.Pointer(&buf)),
		netMaxPreferred, uintptr(unsafe.Pointer(&n)), uintptr(unsafe.Pointer(&total)), 0)
	if r != 0 {
		return nil, fmt.Errorf("NetLocalGroupGetMembers: %d", r)
	}
	defer windows.NetApiBufferFree(buf)
	out := map[string]bool{}
	for _, m := range unsafe.Slice((*memberInfo1)(unsafe.Pointer(buf)), n) {
		if m.usage == windows.SidTypeUser {
			out[m.sid.String()] = true
		}
	}
	return out, nil
}

// Accounts, bilgisayardaki açık (devre dışı olmayan) hesaplardır.
func Accounts() ([]Account, error) {
	adm, err := admins()
	if err != nil {
		return nil, err
	}
	var buf *byte
	var n, total uint32
	if err := windows.NetUserEnum(nil, 20, filterNormal, &buf, netMaxPreferred, &n, &total, nil); err != nil {
		return nil, fmt.Errorf("NetUserEnum: %w", err)
	}
	defer windows.NetApiBufferFree(buf)
	out := []Account{}
	for _, u := range unsafe.Slice((*userInfo20)(unsafe.Pointer(buf)), n) {
		sid, _, _, err := windows.LookupSID("", computerName()+windows.UTF16PtrToString(u.name))
		if err != nil {
			continue
		}
		s := sid.String()
		if u.flags&ufDisabled == 0 {
			out = append(out, Account{SID: s, Name: accountName(sid), Admin: adm[s]})
		}
		delete(adm, s)
	}
	for s := range adm { // yerel olmayan yöneticiler (etki alanı, iş hesabı)
		if sid, err := windows.StringToSid(s); err == nil {
			if name := accountName(sid); name != "" {
				out = append(out, Account{SID: s, Name: name, Admin: true})
			}
		}
	}
	return out, nil
}

// computerName "BILGISAYAR\" döner: kullanıcı ile bilgisayarın adı aynıysa SID karışmasın.
func computerName() string {
	n, err := windows.ComputerName()
	if err != nil {
		return ""
	}
	return n + `\`
}

// IsAdmin: hesap Yöneticiler grubunda ve açık.
func IsAdmin(sid string) bool {
	list, err := Accounts()
	return err == nil && slices.ContainsFunc(list, func(a Account) bool { return a.SID == sid && a.Admin })
}

// SIDOf `ALAN\kullanıcı` adının SID'idir.
func SIDOf(name string) (string, error) {
	sid, _, _, err := windows.LookupSID("", name)
	if err != nil {
		return "", err
	}
	return sid.String(), nil
}
