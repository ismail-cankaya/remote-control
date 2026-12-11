package config

import (
	"os"
	"path/filepath"
	"testing"
)

func TestConfigDefaultsAndValidation(t *testing.T) {
	dir := t.TempDir()
	c, err := Load(filepath.Join(dir, "yok.json"))
	if err != nil || c.Port != 47800 || c.AdminPort != 47801 {
		t.Fatalf("varsayılan: %+v %v", c, err)
	}
	cases := map[string]struct {
		body    string
		ok      bool
		port    int
		admin   int
	}{
		"yalnız port":   {`{"port":48000}`, true, 48000, 47801},
		"ikisi":         {`{"port":48000,"adminPort":48001}`, true, 48000, 48001},
		"sıfır port":    {`{"port":70000}`, false, 0, 0},
		"negatif":       {`{"adminPort":-1}`, false, 0, 0},
		"eşit":          {`{"port":47801}`, false, 0, 0},
		"bozuk JSON":    {`{`, false, 0, 0},
	}
	for name, tc := range cases {
		t.Run(name, func(t *testing.T) {
			p := filepath.Join(dir, name+".json")
			os.WriteFile(p, []byte(tc.body), 0o600)
			c, err := Load(p)
			if tc.ok != (err == nil) {
				t.Fatalf("err = %v, ok bekleniyordu: %v", err, tc.ok)
			}
			if tc.ok && (c.Port != tc.port || c.AdminPort != tc.admin) {
				t.Fatalf("config = %+v", c)
			}
		})
	}
}
