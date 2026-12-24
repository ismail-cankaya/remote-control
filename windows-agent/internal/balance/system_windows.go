//go:build windows

package balance

import (
	"errors"
	"fmt"
	"slices"
	"sync"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

// Bilgisayarın saatleri, dilimleri, oturumları ve hesapları.

var (
	modKernel32 = windows.NewLazySystemDLL("kernel32.dll")
	modAdvapi32 = windows.NewLazySystemDLL("advapi32.dll")
	modWtsapi32 = windows.NewLazySystemDLL("wtsapi32.dll")
	modNetapi32 = windows.NewLazySystemDLL("netapi32.dll")

	procQueryUnbiasedInterruptTime        = modKernel32.NewProc("QueryUnbiasedInterruptTime")
	procGetDynamicTimeZoneInformation     = modKernel32.NewProc("GetDynamicTimeZoneInformation")
	procSystemTimeToTzSpecificLocalTimeEx = modKernel32.NewProc("SystemTimeToTzSpecificLocalTimeEx")
	procEnumDynamicTimeZoneInformation    = modAdvapi32.NewProc("EnumDynamicTimeZoneInformation")
	procWTSQuerySessionInformationW       = modWtsapi32.NewProc("WTSQuerySessionInformationW")
	procWTSDisconnectSession              = modWtsapi32.NewProc("WTSDisconnectSession")
	procNetLocalGroupGetMembers           = modNetapi32.NewProc("NetLocalGroupGetMembers")
)

// Uptime, açılıştan beri geçen süredir; uyku dahildir.
func Uptime() time.Duration { return windows.DurationSinceBoot() }

// Awake, açılıştan beri uyanık geçen süredir.
func Awake() time.Duration {
	var t uint64 // 100 ns
	if r, _, _ := procQueryUnbiasedInterruptTime.Call(uintptr(unsafe.Pointer(&t))); r == 0 {
		return Uptime()
	}
	return time.Duration(t) * 100
}

type dynamicTimeZone struct {
	bias         int32
	standardName [32]uint16
	standardDate windows.Systemtime
	standardBias int32
	daylightName [32]uint16
	daylightDate windows.Systemtime
	daylightBias int32
	key          [128]uint16
	noDaylight   byte
	_            [3]byte
}

// Zone, bilgisayarın saat diliminin Windows adıdır (ör. "Turkey Standard Time").
func Zone() string {
	var z dynamicTimeZone
	procGetDynamicTimeZoneInformation.Call(uintptr(unsafe.Pointer(&z)))
	return windows.UTF16ToString(z.key[:])
}

var zones struct {
	sync.Mutex
	byKey map[string]dynamicTimeZone
}

func zoneOf(key string) (dynamicTimeZone, bool) {
	zones.Lock()
	defer zones.Unlock()
	if zones.byKey == nil {
		m := map[string]dynamicTimeZone{}
		for i := 0; ; i++ {
			var z dynamicTimeZone
			if r, _, _ := procEnumDynamicTimeZoneInformation.Call(uintptr(i), uintptr(unsafe.Pointer(&z))); r != 0 {
				break
			}
			m[windows.UTF16ToString(z.key[:])] = z
		}
		if len(m) == 0 {
			return dynamicTimeZone{}, false
		}
		zones.byKey = m
	}
	z, ok := zones.byKey[key]
	return z, ok
}

func toTime(s windows.Systemtime) time.Time {
	return time.Date(int(s.Year), time.Month(s.Month), int(s.Day), int(s.Hour), int(s.Minute), int(s.Second), 0, time.UTC)
}

// Offset, zone diliminin t anındaki UTC farkıdır (saniye, yaz saati dahil).
func Offset(zone string, t time.Time) (int, bool) {
	z, ok := zoneOf(zone)
	if !ok {
		return 0, false
	}
	u := t.UTC()
	in := windows.Systemtime{Year: uint16(u.Year()), Month: uint16(u.Month()), Day: uint16(u.Day()),
		Hour: uint16(u.Hour()), Minute: uint16(u.Minute()), Second: uint16(u.Second())}
	var out windows.Systemtime
	if r, _, _ := procSystemTimeToTzSpecificLocalTimeEx.Call(uintptr(unsafe.Pointer(&z)), uintptr(unsafe.Pointer(&in)), uintptr(unsafe.Pointer(&out))); r == 0 {
		return 0, false
	}
	return int(toTime(out).Sub(toTime(in)) / time.Second), true
}

const (
	wtsSessionInfoEx = 25
	wtsLocked        = 0
)

// sessionLocked: durumu okunamayan oturum açık sayılır, süresi sayılır.
func sessionLocked(id uint32) bool {
	// WTSINFOEXW'nin başı: düzey, (hizalama), oturum, durum, kilit.
	type infoEx struct {
		level, _, session uint32
		state, flags      int32
	}
	var buf unsafe.Pointer
	var n uint32
	r, _, _ := procWTSQuerySessionInformationW.Call(0, uintptr(id), wtsSessionInfoEx,
		uintptr(unsafe.Pointer(&buf)), uintptr(unsafe.Pointer(&n)))
	if r == 0 || buf == nil {
		return false
	}
	defer windows.WTSFreeMemory(uintptr(buf))
	if uintptr(n) < unsafe.Sizeof(infoEx{}) {
		return false
	}
	info := (*infoEx)(buf)
	return info.level == 1 && info.flags == wtsLocked
}

// Sessions, ekrana bağlı oturumlardır (uzak masaüstü dahil); yalnız SYSTEM okuyabilir.
func Sessions() ([]Session, error) {
	var p *windows.WTS_SESSION_INFO
	var n uint32
	if err := windows.WTSEnumerateSessions(0, 0, 1, &p, &n); err != nil {
		return nil, err
	}
	defer windows.WTSFreeMemory(uintptr(unsafe.Pointer(p)))
	out := []Session{}
	for _, x := range unsafe.Slice(p, n) {
		if x.State != windows.WTSActive {
			continue
		}
		var tok windows.Token
		if err := windows.WTSQueryUserToken(x.SessionID, &tok); err != nil {
			if errors.Is(err, windows.ERROR_NO_TOKEN) {
				continue // oturum açma ekranı
			}
			return nil, fmt.Errorf("WTSQueryUserToken: %w", err)
		}
		tu, err := tok.GetTokenUser()
		tok.Close()
		if err != nil {
			return nil, err
		}
		out = append(out, Session{ID: x.SessionID, SID: tu.User.Sid.String(), Name: accountName(tu.User.Sid), Locked: sessionLocked(x.SessionID)})
	}
	return out, nil
}

// Disconnect oturumu ekrandan ayırır: oturum açma ekranı gelir, programlar açık kalır.
func Disconnect(id uint32) error {
	if r, _, err := procWTSDisconnectSession.Call(0, uintptr(id), 0); r == 0 {
		return fmt.Errorf("WTSDisconnectSession: %w", err)
	}
	return nil
}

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

// AsksPassword: yönetici izni (UAC) penceresi "Evet" yerine şifre istiyor. Okunamazsa true:
// yanlış uyarı verilmez.
func AsksPassword() bool {
	k, err := registry.OpenKey(registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System`, registry.QUERY_VALUE)
	if err != nil {
		return true
	}
	defer k.Close()
	if on, _, err := k.GetIntegerValue("EnableLUA"); err == nil && on == 0 {
		return false
	}
	v, _, err := k.GetIntegerValue("ConsentPromptBehaviorAdmin")
	return err == nil && (v == 1 || v == 3) // 1: güvenli masaüstünde şifre, 3: şifre
}
