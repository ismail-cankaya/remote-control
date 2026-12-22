// Package apps, PC'de yüklü uygulama ve oyunları listeler, simgelerini alır ve açar
// (ADR-0037). Kumanda yalnız listedeki kimliği gönderir; yol ya da argüman kabul edilmez.
package apps

import (
	"context"
	"encoding/json"
	"path"
	"sort"
	"strings"
	"unicode"
)

const (
	SourceStart = "start" // Başlat menüsü ve Microsoft Store
	SourceSteam = "steam"
	SourceEpic  = "epic"

	// Sınırlar (protocol/README.md §5.11).
	MaxApps    = 2000
	MaxNameLen = 260
	MaxIDLen   = 512
	// maxListBytes, listenin JSON boyutudur; 1 MiB'lık mesaj sınırına zarf payı bırakır.
	maxListBytes = 900 << 10
	// maxFileBytes, okunan mağaza dosyalarının üst sınırıdır.
	maxFileBytes = 1 << 20
)

// App, listedeki bir uygulamadır. JSON'a yazılmayan alanlar PC'den çıkmaz.
type App struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Source string `json:"source"`

	// Open, kabuğa verilen açma adresi (shell:AppsFolder\…, steam://…).
	Open string `json:"-"`
	// Target, bilinen .exe yolu; pencereyi uygulamayla eşler.
	Target string `json:"-"`
	// Dir, oyunun kurulum klasörü; içindeki her .exe bu oyunundur.
	Dir string `json:"-"`
	// Icon, simgenin alınacağı dosya; boşsa Open'dan alınır.
	Icon string `json:"-"`
}

// Source, bir uygulama kaynağıdır. Kaynak yoksa (ör. Steam kurulu değil) boş liste döner.
type Source interface {
	List(ctx context.Context) ([]App, error)
}

// Merge listeleri birleştirir. Önce gelen liste önceliklidir: aynı adlı oyun hem mağazada
// hem Başlat menüsünde varsa mağaza kaydı kalır. Sonuç ada göre sıralı ve sınırlıdır.
func Merge(lists ...[]App) []App {
	var out []App
	ids := map[string]bool{}
	names := map[string]string{} // katlanmış ad → kaynak
	sameApp := map[string]bool{} // kaynak + ad + hedef
	for _, list := range lists {
		for _, a := range list {
			a.Name = cleanName(a.Name)
			if a.Name == "" || a.ID == "" || len(a.ID) > MaxIDLen || ids[a.ID] {
				continue
			}
			if a.Source == SourceStart && isJunk(a) {
				continue
			}
			key := foldName(a.Name)
			if src, ok := names[key]; ok && src != a.Source {
				continue
			}
			dup := a.Source + "\x00" + key + "\x00" + strings.ToLower(a.Target)
			if a.Target != "" && sameApp[dup] {
				continue
			}
			ids[a.ID], names[key], sameApp[dup] = true, a.Source, true
			out = append(out, a)
		}
	}
	sort.SliceStable(out, func(i, j int) bool { return foldName(out[i].Name) < foldName(out[j].Name) })
	return limit(out, MaxApps, maxListBytes)
}

func limit(list []App, maxCount, maxBytes int) []App {
	size := 0
	for i, a := range list {
		b, _ := json.Marshal(a)
		size += len(b) + 1
		if i >= maxCount || size > maxBytes {
			return list[:i]
		}
	}
	return list
}

// cleanName denetim karakterlerini atar, boşlukları sadeleştirir ve adı kısaltır.
func cleanName(s string) string {
	s = strings.Map(func(r rune) rune {
		if unicode.IsControl(r) {
			return ' '
		}
		return r
	}, strings.ToValidUTF8(s, ""))
	s = strings.Join(strings.Fields(s), " ")
	if r := []rune(s); len(r) > MaxNameLen {
		s = string(r[:MaxNameLen])
	}
	return s
}

var nameFold = strings.NewReplacer("™", "", "®", "", "©", "", "İ", "i", "I", "i", "ı", "i")

// foldName, karşılaştırma için adı katlar: büyük/küçük harf, Türkçe i ve marka imleri.
func foldName(s string) string {
	return strings.Join(strings.Fields(strings.ToLower(nameFold.Replace(s))), " ")
}

var junkExt = map[string]bool{
	".chm": true, ".hlp": true, ".txt": true, ".rtf": true, ".pdf": true, ".md": true,
	".htm": true, ".html": true, ".url": true, ".ini": true, ".log": true, ".xps": true,
}

var junkWords = []string{
	"uninstall", "kaldir", "readme", "read me", "release notes", "changelog", "what's new",
	"documentation", "belgeleri", "user guide", "user manual", "website", "web sitesi", "home page",
}

// isJunk: kaldırma, yardım ve belge kısayolları. Store uygulamaları (kimliğinde "!") elenmez.
func isJunk(a App) bool {
	raw := strings.ToLower(strings.TrimPrefix(a.ID, SourceStart+":"))
	if strings.HasPrefix(raw, "http:") || strings.HasPrefix(raw, "https:") {
		return true
	}
	target := strings.ToLower(strings.ReplaceAll(a.Target, `\`, "/"))
	if target == "" {
		target = strings.ReplaceAll(raw, `\`, "/")
	}
	if junkExt[path.Ext(target)] {
		return true
	}
	if strings.Contains(raw, "!") {
		return false
	}
	base := path.Base(target)
	if strings.HasPrefix(base, "unins") && strings.HasSuffix(base, ".exe") {
		return true
	}
	name := foldName(a.Name)
	for _, w := range junkWords {
		if strings.Contains(name, w) {
			return true
		}
	}
	return name == "help" || name == "yardim" || strings.HasSuffix(name, " help") || strings.HasSuffix(name, " yardimi")
}
