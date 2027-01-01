package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestConfigDefaultsAndValidation(t *testing.T) {
	dir := t.TempDir()
	c, err := Load(filepath.Join(dir, "yok.json"))
	if err != nil || c.Port != 47800 || c.AdminPort != 47801 {
		t.Fatalf("varsayılan: %+v %v", c, err)
	}
	cases := map[string]struct {
		body  string
		ok    bool
		port  int
		admin int
	}{
		"yalnız port": {`{"port":48000}`, true, 48000, 47801},
		"ikisi":       {`{"port":48000,"adminPort":48001}`, true, 48000, 48001},
		"sıfır port":  {`{"port":70000}`, false, 0, 0},
		"negatif":     {`{"adminPort":-1}`, false, 0, 0},
		"eşit":        {`{"port":47801}`, false, 0, 0},
		"bozuk JSON":  {`{`, false, 0, 0},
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

func TestSettingsDefaultAndRoundTrip(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, []byte(`{"port": 47900, "gelecek": {"x": 1}}`), 0o600); err != nil {
		t.Fatal(err)
	}
	s, err := OpenSettings(path)
	if err != nil {
		t.Fatal(err)
	}
	if s.ElevationMethod() != ElevationPassword {
		t.Fatalf("varsayılan = %q", s.ElevationMethod())
	}
	if err := s.SetElevationMethod(ElevationPrompt); err != nil {
		t.Fatal(err)
	}
	if s.ElevationMethod() != ElevationPrompt {
		t.Fatal("bellekte değişmedi")
	}
	c, err := Load(path)
	if err != nil || c.Port != 47900 || c.ElevationMethod != ElevationPrompt {
		t.Fatalf("Load = %+v, %v", c, err)
	}
	b, _ := os.ReadFile(path)
	if !strings.Contains(string(b), `"gelecek"`) {
		t.Fatalf("bilinmeyen alan kayboldu: %s", b)
	}
	s2, _ := OpenSettings(path)
	if s2.ElevationMethod() != ElevationPrompt {
		t.Fatal("yeniden açınca kayıp")
	}
}

func TestSettingsInvalid(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	s, err := OpenSettings(path) // dosya yok
	if err != nil {
		t.Fatal(err)
	}
	if err := s.SetElevationMethod("pin"); err == nil {
		t.Fatal("geçersiz yöntem kabul edildi")
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatal("geçersiz değer dosya yazdı")
	}
	if err := os.WriteFile(path, []byte(`{"elevationMethod":"pin"}`), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := Load(path); err == nil {
		t.Fatal("geçersiz elevationMethod yüklendi")
	}
}

func TestLanguage(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, []byte(`{"language":"de"}`), 0o600); err != nil {
		t.Fatal(err)
	}
	s, err := OpenSettings(path) // bilinmeyen dil servisi durdurmaz
	if err != nil || s.Language() != "tr" {
		t.Fatalf("%v, %v", s, err)
	}
	if s.SetLanguage("de") == nil {
		t.Fatal("bilinmeyen dil kaydedildi")
	}
	if err := s.SetLanguage("en"); err != nil || s.Language() != "en" {
		t.Fatal(err)
	}
	if c, err := Load(path); err != nil || c.Language != "en" {
		t.Fatalf("%+v, %v", c, err)
	}
}

func TestAllowHiddenIndicatorDefaultsOffAndPersists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, []byte(`{"elevationMethod": "prompt", "gelecek": 1}`), 0o600); err != nil {
		t.Fatal(err)
	}
	s, err := OpenSettings(path)
	if err != nil {
		t.Fatal(err)
	}
	if s.AllowHiddenIndicator() {
		t.Fatal("varsayılan kapalı olmalı")
	}
	if err := s.SetAllowHiddenIndicator(true); err != nil {
		t.Fatal(err)
	}
	if !s.AllowHiddenIndicator() {
		t.Fatal("bellekte değişmedi")
	}
	c, err := Load(path)
	if err != nil || !c.AllowHiddenIndicator || c.ElevationMethod != ElevationPrompt {
		t.Fatalf("Load = %+v, %v", c, err)
	}
	b, _ := os.ReadFile(path)
	if !strings.Contains(string(b), `"gelecek"`) {
		t.Fatalf("bilinmeyen alan kayboldu: %s", b)
	}
	s2, _ := OpenSettings(path)
	if !s2.AllowHiddenIndicator() || s2.ElevationMethod() != ElevationPrompt {
		t.Fatal("yeniden açınca kayıp")
	}
}

func TestAllowSasDefaultsOffAndPersists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	s, err := OpenSettings(path)
	if err != nil {
		t.Fatal(err)
	}
	if s.AllowSas() || s.SasTouched() {
		t.Fatal("varsayılan açık")
	}
	if err := s.SetAllowSas(true); err != nil {
		t.Fatal(err)
	}
	if err := s.SetSasTouched(true); err != nil {
		t.Fatal(err)
	}
	s2, err := OpenSettings(path)
	if err != nil {
		t.Fatal(err)
	}
	if !s2.AllowSas() || !s2.SasTouched() || s2.ElevationMethod() != ElevationPassword {
		t.Fatalf("kalıcı değil: %v %v", s2.AllowSas(), s2.SasTouched())
	}
}

func TestAllowClipboardDefaultsOnAndPersists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	// Faz 11 öncesi dosya: alan yok.
	if err := os.WriteFile(path, []byte(`{"port":47800,"allowSas":true}`), 0o600); err != nil {
		t.Fatal(err)
	}
	s, err := OpenSettings(path)
	if err != nil || !s.AllowClipboard() {
		t.Fatalf("varsayılan kapalı: %v", err)
	}
	if err := s.SetAllowClipboard(false); err != nil {
		t.Fatal(err)
	}
	if s, err = OpenSettings(path); err != nil || s.AllowClipboard() || !s.AllowSas() {
		t.Fatalf("kalıcı değil: %v", err)
	}
}

func TestAllowAudioDefaultsOffAndPersists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	s, err := OpenSettings(path)
	if err != nil || s.AllowAudio() {
		t.Fatalf("varsayılan açık: %v", err)
	}
	if err := s.SetAllowAudio(true); err != nil {
		t.Fatal(err)
	}
	if s, err = OpenSettings(path); err != nil || !s.AllowAudio() || !s.AllowClipboard() {
		t.Fatalf("kalıcı değil: %v", err)
	}
}

func TestAllowDirectCallDefaultsOffAndPersists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	s, err := OpenSettings(path)
	if err != nil || s.AllowDirectCall() {
		t.Fatalf("varsayılan açık: %v", err)
	}
	if err := s.SetAllowDirectCall(true); err != nil {
		t.Fatal(err)
	}
	if s, err = OpenSettings(path); err != nil || !s.AllowDirectCall() || s.AllowAudio() {
		t.Fatalf("kalıcı değil: %v", err)
	}
}

func TestAllowBluetoothDefaultsOnAndPersists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	s, err := OpenSettings(path)
	if err != nil || !s.AllowBluetooth() {
		t.Fatalf("varsayılan kapalı: %v", err)
	}
	if err := s.SetAllowBluetooth(false); err != nil {
		t.Fatal(err)
	}
	if s, err = OpenSettings(path); err != nil || s.AllowBluetooth() {
		t.Fatalf("kalıcı değil: %v", err)
	}
}
