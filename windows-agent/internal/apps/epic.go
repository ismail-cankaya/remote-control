package apps

import (
	"context"
	"encoding/json"
	"net/url"
	"path/filepath"
	"slices"
	"strings"
)

// Epic, Epic Games Launcher'ın kurulum bildirimlerini okur.
type Epic struct {
	// Dir, bildirim klasörüdür (…\Epic\EpicGamesLauncher\Data\Manifests).
	Dir string
}

func (e Epic) List(ctx context.Context) ([]App, error) {
	files, err := filepath.Glob(filepath.Join(globEscape(e.Dir), "*.item"))
	if err != nil {
		return nil, err
	}
	var out []App
	for _, f := range files {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		if a, ok := epicApp(f); ok {
			out = append(out, a)
		}
	}
	return out, nil
}

func epicApp(file string) (App, bool) {
	b, err := readFile(file)
	if err != nil {
		return App{}, false
	}
	var m struct {
		DisplayName          string
		AppName              string
		MainGameAppName      string
		CatalogNamespace     string
		CatalogItemID        string `json:"CatalogItemId"`
		InstallLocation      string
		LaunchExecutable     string
		BIsIncompleteInstall bool `json:"bIsIncompleteInstall"`
		AppCategories        []string
	}
	if json.Unmarshal(b, &m) != nil || m.DisplayName == "" || m.AppName == "" || m.BIsIncompleteInstall {
		return App{}, false
	}
	// Eklentiler ve ek içerik ayrı bildirimdir; kendi başına açılmaz.
	if m.MainGameAppName != "" && m.MainGameAppName != m.AppName {
		return App{}, false
	}
	if slices.Contains(m.AppCategories, "addons") {
		return App{}, false
	}
	// Çalıştırılacak dosyası olmayan kayıt (ör. Unreal Engine içeriği) açılamaz.
	if m.LaunchExecutable == "" {
		return App{}, false
	}
	ref := escape(m.AppName)
	if m.CatalogNamespace != "" && m.CatalogItemID != "" {
		ref = escape(m.CatalogNamespace + ":" + m.CatalogItemID + ":" + m.AppName)
	}
	a := App{
		ID: SourceEpic + ":" + m.AppName, Name: m.DisplayName, Source: SourceEpic,
		Open: "com.epicgames.launcher://apps/" + ref + "?action=launch&silent=true",
	}
	if filepath.IsAbs(m.InstallLocation) {
		a.Dir = filepath.Clean(m.InstallLocation)
		if exe := filepath.FromSlash(m.LaunchExecutable); filepath.IsLocal(exe) {
			a.Target = filepath.Join(a.Dir, exe)
			a.Icon = a.Target
		}
	}
	return a, true
}

// escape, adres içinde anlamı olan her karakteri kaçırır (boşluk %20).
func escape(s string) string { return strings.ReplaceAll(url.QueryEscape(s), "+", "%20") }
