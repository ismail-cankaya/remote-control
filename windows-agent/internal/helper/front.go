package helper

import (
	"path/filepath"
	"slices"
	"strings"
	"unicode"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/winlist"
)

// FrontApp, süre sınırında bir uygulamanın kimliğidir (ADR-0068). Keys[0] sürenin yazıldığı addır;
// ötekiler aynı uygulamanın başka yollardan tanınan adlarıdır.
type FrontApp struct {
	Keys []string `json:"keys"`
	Name string   `json:"name"`
	// Shade: öndeki, karartma penceresinin kendisi (parola yazılıyor); altındaki uygulama sürer.
	Shade bool `json:"-"`
}

const maxFrontKeys = 8

// frontApp öndeki pencereyi tanır. Sıra: paket kimliği, listede olan pencere kimliği ya da oyun
// klasörü, dosyanın sürüm bilgisi, dosya adı.
func frontApp(f winlist.Front, match func(aumid, exe string) ([]string, string), info func(exe string) winlist.FileInfo) (FrontApp, bool) {
	aumid := f.AUMID
	if f.Package != "" {
		aumid = f.Package
	}
	ids, name := match(aumid, f.Exe)
	var fi winlist.FileInfo
	if f.Exe != "" {
		fi = info(f.Exe)
	}
	var keys []string
	add := func(k string) {
		if k != "" && len(k) <= apps.MaxIDLen && len(keys) < maxFrontKeys && !slices.Contains(keys, k) {
			keys = append(keys, k)
		}
	}
	if f.Package != "" {
		add(apps.SourceStart + ":" + f.Package)
	}
	file := fi.Key()
	if name != "" && len(ids) > 0 && !viaTarget(ids[0], aumid) {
		add(ids[0])
	}
	add(file)
	if file == "" && f.Exe != "" {
		add("exe:" + strings.ToLower(filepath.Base(f.Exe)))
	}
	for _, id := range ids {
		add(id)
	}
	if len(keys) == 0 {
		return FrontApp{}, false
	}
	base := ""
	if f.Exe != "" {
		base = strings.TrimSuffix(filepath.Base(f.Exe), filepath.Ext(f.Exe))
	}
	for _, n := range []string{fi.Description, fi.Product, base, f.Package} {
		if name == "" {
			name = n
		}
	}
	return FrontApp{Keys: keys, Name: cleanApp(name)}, true
}

// viaTarget: kimlik pencereden ya da oyun klasöründen değil, .exe yolundan bulundu.
func viaTarget(id, aumid string) bool {
	return strings.HasPrefix(id, apps.SourceStart+":") && !strings.EqualFold(id, apps.SourceStart+":"+aumid)
}

// listedApp listeden seçilen uygulamanın kimliğidir.
func listedApp(a apps.App, info func(exe string) winlist.FileInfo) FrontApp {
	keys := []string{a.ID}
	if a.Target != "" {
		if k := info(a.Target).Key(); k != "" {
			keys = append(keys, k)
		} else {
			keys = append(keys, "exe:"+strings.ToLower(filepath.Base(a.Target)))
		}
	}
	return FrontApp{Keys: keys, Name: cleanApp(a.Name)}
}

func cleanApp(s string) string {
	s = strings.Join(strings.FieldsFunc(strings.ToValidUTF8(s, ""), func(r rune) bool {
		return unicode.IsSpace(r) || unicode.IsControl(r)
	}), " ")
	if r := []rune(s); len(r) > 100 {
		s = string(r[:100])
	}
	return s
}
