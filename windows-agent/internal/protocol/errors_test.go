package protocol

import (
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"testing"
)

// README §3'teki hata kodu tablosu ile AllCodes birebir aynı olmalı:
// şartnameye eklenen kod Go'da unutulmasın.
func TestErrorCodesMatchReadme(t *testing.T) {
	b, err := os.ReadFile(filepath.Join(vectorsDir, "..", "README.md"))
	if err != nil {
		t.Fatal(err)
	}
	s := string(b)
	start := strings.Index(s, "## 3. Hata Kodları")
	end := strings.Index(s, "## 4.")
	if start < 0 || end < start {
		t.Fatal("README §3 bulunamadı")
	}
	var want []string
	for _, m := range regexp.MustCompile("(?m)^\\| `([a-z_]+)` \\|").FindAllStringSubmatch(s[start:end], -1) {
		want = append(want, m[1])
	}
	got := slices.Clone(AllCodes)
	slices.Sort(want)
	slices.Sort(got)
	if !slices.Equal(got, want) {
		t.Errorf("AllCodes = %v, README §3 = %v", got, want)
	}
	if CodeNotFound != "not_found" || CodeConflict != "conflict" {
		t.Error("yeni kod sabitleri yanlış")
	}
}
