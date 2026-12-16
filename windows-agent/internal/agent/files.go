package agent

import (
	"os"
	"path/filepath"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"

	"remotecontrol/windows-agent/internal/fsops"
)

// fileSystem, telefonun dosya erişimini sınırlar (ADR-0023): ajanın veri
// klasörü her işleme yasak, kurulum klasörü (çalışan ikili dosyalar) salt
// okunur; FSAllowed verilmişse yalnız oradaki kökler.
func fileSystem(opt Options) *fsops.FS {
	o := fsops.Options{
		Forbidden:  []string{opt.DataDir},
		Allowed:    opt.FSAllowed,
		ProfileDir: profileDir,
	}
	if exe, err := os.Executable(); err == nil {
		o.ReadOnly = []string{filepath.Dir(exe)}
	}
	return fsops.New(o)
}

// profileDir, kısayollar (Masaüstü/Belgeler/İndirilenler) için etkin konsol
// kullanıcısının profil klasörüdür; oturum yoksa son oturum açan kullanıcının.
func profileDir() (string, bool) {
	if sid := windows.WTSGetActiveConsoleSessionId(); sid != 0xFFFFFFFF {
		var tok windows.Token
		if windows.WTSQueryUserToken(sid, &tok) == nil { // yalnız SYSTEM olarak çalışır
			defer tok.Close()
			if p, err := tok.GetUserProfileDirectory(); err == nil && p != "" {
				return p, true
			}
		}
	}
	return lastLoggedOnProfile()
}

// lastLoggedOnProfile, LogonUI'nin son kullanıcısının profil yolunu okur.
func lastLoggedOnProfile() (string, bool) {
	k, err := registry.OpenKey(registry.LOCAL_MACHINE,
		`SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\LogonUI`, registry.QUERY_VALUE)
	if err != nil {
		return "", false
	}
	sid, _, err := k.GetStringValue("LastLoggedOnUserSID")
	k.Close()
	if err != nil || sid == "" {
		return "", false
	}
	pk, err := registry.OpenKey(registry.LOCAL_MACHINE,
		`SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\`+sid, registry.QUERY_VALUE)
	if err != nil {
		return "", false
	}
	defer pk.Close()
	p, _, err := pk.GetStringValue("ProfileImagePath")
	if err != nil || p == "" {
		return "", false
	}
	if x, err := registry.ExpandString(p); err == nil {
		p = x
	}
	return p, true
}
