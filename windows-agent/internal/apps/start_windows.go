//go:build windows

package apps

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"

	"remotecontrol/windows-agent/internal/shellcom"
)

var (
	shell32                         = windows.NewLazySystemDLL("shell32.dll")
	procSHCreateItemFromParsingName = shell32.NewProc("SHCreateItemFromParsingName")

	iidShellItem2      = shellcom.GUID("{7E9FB0D3-919F-4307-AB2E-9B1860310C93}")
	iidEnumShellItems  = shellcom.GUID("{70629033-E363-4A28-A567-0DB78006E6D7}")
	bhidEnumItems      = shellcom.GUID("{94F60519-2850-4924-AA5A-D15E84868039}")
	keyLinkTargetPath  = shellcom.PropertyKey{FmtID: shellcom.GUID("{B9B4B3FC-2B51-4A42-B5D8-324146AFCF25}"), PID: 2}
	appsFolder         = `shell:AppsFolder`
	maxAppsFolderItems = 5000
)

const (
	itemBindToHandler = 3
	itemDisplayName   = 5
	item2GetString    = 17
	enumNext          = 3

	sigdnNormal                = 0
	sigdnParentRelativeParsing = 0x80018001
)

// StartMenu, Windows'un "Uygulamalar" klasörüdür: Başlat menüsü kısayolları ve Store.
type StartMenu struct{}

func (StartMenu) List(ctx context.Context) (out []App, err error) {
	shellcom.RunSTA(func() { out, err = listAppsFolder(ctx) })
	return out, err
}

func shellItem(name string, iid *windows.GUID) (*shellcom.Obj, error) {
	p, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return nil, err
	}
	var it *shellcom.Obj
	r, _, _ := procSHCreateItemFromParsingName.Call(uintptr(unsafe.Pointer(p)), 0,
		uintptr(unsafe.Pointer(iid)), uintptr(unsafe.Pointer(&it)))
	if err := shellcom.Check(r); err != nil {
		return nil, err
	}
	return it, nil
}

func listAppsFolder(ctx context.Context) ([]App, error) {
	folder, err := shellItem(appsFolder, &iidShellItem2)
	if err != nil {
		return nil, fmt.Errorf("AppsFolder: %w", err)
	}
	defer folder.Release()
	var enum *shellcom.Obj
	if err := folder.Call(itemBindToHandler, 0, uintptr(unsafe.Pointer(&bhidEnumItems)),
		uintptr(unsafe.Pointer(&iidEnumShellItems)), uintptr(unsafe.Pointer(&enum))); err != nil {
		return nil, fmt.Errorf("AppsFolder listesi: %w", err)
	}
	defer enum.Release()
	var out []App
	for range maxAppsFolderItems {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		var it *shellcom.Obj
		var n uint32
		if err := enum.Call(enumNext, 1, uintptr(unsafe.Pointer(&it)), uintptr(unsafe.Pointer(&n))); err != nil {
			return nil, fmt.Errorf("AppsFolder listesi: %w", err)
		}
		if n == 0 || it == nil {
			break
		}
		if a, ok := startApp(it); ok {
			out = append(out, a)
		}
		it.Release()
	}
	return out, nil
}

func startApp(it *shellcom.Obj) (App, bool) {
	id, name := displayName(it, sigdnParentRelativeParsing), displayName(it, sigdnNormal)
	if id == "" || name == "" {
		return App{}, false
	}
	a := App{ID: SourceStart + ":" + id, Name: name, Source: SourceStart, Open: appsFolder + `\` + id}
	// IEnumShellItems'ın verdiği nesne IShellItem2'dir; yine de arayüz sorulur.
	var it2 *shellcom.Obj
	if it.Call(0, uintptr(unsafe.Pointer(&iidShellItem2)), uintptr(unsafe.Pointer(&it2))) == nil && it2 != nil {
		var p *uint16
		if it2.Call(item2GetString, uintptr(unsafe.Pointer(&keyLinkTargetPath)), uintptr(unsafe.Pointer(&p))) == nil {
			a.Target = shellcom.TakeString(p)
		}
		it2.Release()
	}
	if a.Target == "" {
		a.Target = knownFolderTarget(id)
	}
	return a, true
}

func displayName(it *shellcom.Obj, kind uintptr) string {
	var p *uint16
	if it.Call(itemDisplayName, kind, uintptr(unsafe.Pointer(&p))) != nil {
		return ""
	}
	return shellcom.TakeString(p)
}

// knownFolderTarget, `{klasör GUID'i}\yol\x.exe` biçimindeki kimliği tam yola çevirir.
func knownFolderTarget(id string) string {
	guid, rest, ok := strings.Cut(id, `\`)
	if !ok || !strings.HasPrefix(guid, "{") {
		return ""
	}
	g, err := windows.GUIDFromString(guid)
	if err != nil {
		return ""
	}
	f := windows.KNOWNFOLDERID(g)
	dir, err := windows.KnownFolderPath(&f, 0)
	if err != nil {
		return ""
	}
	return filepath.Join(dir, rest)
}

// steamRoot, Steam'in kullanıcı için kayıtlı klasörüdür.
func steamRoot() string {
	k, err := registry.OpenKey(registry.CURRENT_USER, `Software\Valve\Steam`, registry.QUERY_VALUE)
	if err != nil {
		return ""
	}
	defer k.Close()
	p, _, err := k.GetStringValue("SteamPath")
	if err != nil {
		return ""
	}
	p = filepath.FromSlash(p)
	if !filepath.IsAbs(p) {
		return ""
	}
	return p
}

// steamIcon, Steam'in "yüklü programlar" kaydındaki simge dosyasıdır.
func steamIcon(id string) string {
	for _, view := range []uint32{registry.WOW64_64KEY, registry.WOW64_32KEY} {
		k, err := registry.OpenKey(registry.LOCAL_MACHINE,
			`SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App `+id, registry.QUERY_VALUE|view)
		if err != nil {
			continue
		}
		p, _, err := k.GetStringValue("DisplayIcon")
		k.Close()
		if err != nil {
			continue
		}
		if p = strings.Trim(p, `"`); filepath.IsAbs(p) {
			return p
		}
	}
	return ""
}

// Sources, bu PC'nin kaynakları; mağazalar Başlat menüsünden önce gelir ([Merge]).
func Sources() []*NamedSource {
	return []*NamedSource{
		Named(SourceSteam, Steam{Root: steamRoot}),
		Named(SourceEpic, Epic{Dir: filepath.Join(os.Getenv("ProgramData"), `Epic\EpicGamesLauncher\Data\Manifests`)}),
		Named(SourceStart, StartMenu{}),
	}
}
