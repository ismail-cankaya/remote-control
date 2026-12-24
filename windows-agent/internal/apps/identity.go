package apps

import (
	"path/filepath"
	"strings"
)

// Match, öndeki uygulamanın listedeki bütün karşılıklarıdır: pencere kimliği, oyun klasörü, .exe
// yolu. Aynı .exe'ye giden kısayolların hepsi döner; kullanıcının eklediği ikinci bir kısayol
// eşlemeyi bozmaz. name en iyi eşleşmenin adıdır.
func (c *Catalog) Match(aumid, exe string) (ids []string, name string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	key := ""
	if exe != "" {
		key = pathKey(exe)
	}
	var targets []App
	for _, a := range c.apps {
		switch {
		case aumid != "" && a.Source == SourceStart && strings.EqualFold(a.ID, SourceStart+":"+aumid),
			key != "" && a.Dir != "" && strings.HasPrefix(key, pathKey(a.Dir)+string(filepath.Separator)):
			ids = append(ids, a.ID)
			if name == "" {
				name = a.Name
			}
		case key != "" && a.Target != "" && pathKey(a.Target) == key:
			targets = append(targets, a)
		}
	}
	for _, a := range targets {
		ids = append(ids, a.ID)
	}
	if name == "" && len(targets) == 1 {
		name = targets[0].Name
	}
	return ids, name
}
