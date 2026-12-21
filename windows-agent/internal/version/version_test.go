package version

import (
	"os"
	"path/filepath"
	"regexp"
	"testing"
)

// TestVersionMatchesApps, sürümün tek kaynakta tutulduğunu denetler: ajan, kumanda uygulamaları
// (pubspec, derleme numarası hariç) ve rc_ui'nin hello'da gönderdiği sürüm aynı olmalı.
func TestVersionMatchesApps(t *testing.T) {
	root := filepath.Join("..", "..", "..")
	cases := []struct {
		file string
		re   *regexp.Regexp
	}{
		{"desktop-app/pubspec.yaml", regexp.MustCompile(`(?m)^version:\s*([0-9.]+)\+\d+\s*$`)},
		{"mobile-app/pubspec.yaml", regexp.MustCompile(`(?m)^version:\s*([0-9.]+)\+\d+\s*$`)},
		{"packages/rc_ui/lib/src/version.dart", regexp.MustCompile(`rcAppVersion = '([0-9.]+)'`)},
	}
	for _, c := range cases {
		b, err := os.ReadFile(filepath.Join(root, filepath.FromSlash(c.file)))
		if err != nil {
			t.Fatalf("%s: %v", c.file, err)
		}
		m := c.re.FindSubmatch(b)
		if m == nil {
			t.Fatalf("%s: sürüm satırı bulunamadı", c.file)
		}
		if got := string(m[1]); got != Version {
			t.Errorf("%s sürümü %s, ajan %s", c.file, got, Version)
		}
	}
}
