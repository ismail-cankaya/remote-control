// Package config, %ProgramData%\RemoteControl\config.json ayarlarını okur.
package config

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"sync"

	"remotecontrol/windows-agent/internal/lang"
)

const (
	DefaultPort      = 47800
	DefaultAdminPort = 47801
)

// Yönetici kontrolü onay yöntemleri (ADR-0028, protocol/README.md §5.3).
const (
	ElevationPassword = "password"
	ElevationPrompt   = "prompt"
)

// ValidElevationMethod yöntem adını denetler.
func ValidElevationMethod(m string) bool { return m == ElevationPassword || m == ElevationPrompt }

// ValidElevationIdle, Yönetici Modu'nun seçilebilen boşta kalma dakikalarıdır (ADR-0063).
func ValidElevationIdle(n int) bool { return slices.Contains([]int{5, 10, 15, 30, 60}, n) }

// Config, ajanın ayarlarıdır. Dosyada olmayan alan varsayılanını alır.
type Config struct {
	Port            int    `json:"port"`
	AdminPort       int    `json:"adminPort"`
	ElevationMethod string `json:"elevationMethod"`
	// ElevationIdleMinutes: Yönetici Modu bu kadar dakika dokunulmazsa kapanır.
	ElevationIdleMinutes int `json:"elevationIdleMinutes"`
	// AllowHiddenIndicator: yönetici onaylı ("yönetici olarak bağlan") yayında "ekran izleniyor"
	// göstergesi gizlenebilir (ADR-0029). Varsayılan kapalı; yalnız PC'den değişir.
	AllowHiddenIndicator bool `json:"allowHiddenIndicator"`
	// AllowSas: kumanda uzaktan Ctrl+Alt+Del gönderebilir (ADR-0035). Varsayılan kapalı;
	// yalnız PC'den değişir.
	AllowSas bool `json:"allowSas"`
	// AllowClipboard: kumandalar pano metnini okuyup yazabilir (ADR-0038). Varsayılan açık;
	// yalnız PC'den değişir.
	AllowClipboard bool `json:"allowClipboard"`
	// AllowAudio: kumandalar bilgisayarın sesini sormadan dinleyebilir (ADR-0047). Varsayılan
	// kapalı: her dinlemede bu PC'de sorulur; yalnız PC'den değişir.
	AllowAudio bool `json:"allowAudio"`
	// AllowDirectCall: Yönetici Modu açık kumandanın görüşmesi sorulmadan başlar (ADR-0116).
	// Varsayılan kapalı; yalnız PC'den değişir.
	AllowDirectCall bool `json:"allowDirectCall"`
	// AllowBluetooth: eşleşmiş kumandalar ağ yokken Bluetooth'tan bağlanabilir (ADR-0042).
	// Varsayılan açık; yalnız PC'den değişir.
	AllowBluetooth bool `json:"allowBluetooth"`
	// StrictMode: uzaktan yapılan her işlem Yönetici Modu ister (ADR-0065). Varsayılan kapalı;
	// yalnız PC'den değişir.
	StrictMode bool `json:"strictMode"`
	// Language: bu bilgisayarda gösterilen yazıların dili, tr ya da en (ADR-0093).
	Language string `json:"language"`
	// SasPolicyTouched: SoftwareSASGeneration ilkesindeki biti ajan açtı (geri alınacak).
	SasPolicyTouched bool `json:"sasPolicyTouched"`
}

// Load, path'i okur; dosya yoksa varsayılanlar. Geçersiz port veya eşit portlar hatadır.
func Load(path string) (Config, error) {
	c := Config{Port: DefaultPort, AdminPort: DefaultAdminPort, ElevationMethod: ElevationPassword, ElevationIdleMinutes: 10, Language: lang.Turkish, AllowClipboard: true, AllowBluetooth: true}
	b, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return c, nil
	}
	if err != nil {
		return Config{}, err
	}
	if err := json.Unmarshal(b, &c); err != nil {
		return Config{}, fmt.Errorf("config.json çözülemedi: %w", err)
	}
	for _, p := range []int{c.Port, c.AdminPort} {
		if p < 1 || p > 65535 {
			return Config{}, fmt.Errorf("config.json: geçersiz port %d", p)
		}
	}
	if !ValidElevationMethod(c.ElevationMethod) {
		return Config{}, fmt.Errorf("config.json: geçersiz elevationMethod %q", c.ElevationMethod)
	}
	if !ValidElevationIdle(c.ElevationIdleMinutes) {
		return Config{}, fmt.Errorf("config.json: geçersiz elevationIdleMinutes %d", c.ElevationIdleMinutes)
	}
	if !lang.Valid(c.Language) { // görünüşü etkiler; servisi durdurmaz
		c.Language = lang.Turkish
	}
	if c.Port == c.AdminPort {
		return Config{}, fmt.Errorf("config.json: port ve adminPort aynı olamaz (%d)", c.Port)
	}
	return c, nil
}

// Settings, PC'den değiştirilebilen ayarlardır (admin.settings.*). Değişiklik config.json'a
// atomik yazılır; dosyadaki diğer alanlar korunur.
type Settings struct {
	path   string
	mu     sync.Mutex
	method string
	hidden bool
	sas    bool
	sasPol bool
	clip   bool
	audio  bool
	call   bool
	bt     bool
	strict bool
	idle   int
	lang   string
}

// OpenSettings ayarları path'ten okur (dosya yoksa varsayılanlar).
func OpenSettings(path string) (*Settings, error) {
	c, err := Load(path)
	if err != nil {
		return nil, err
	}
	return &Settings{path: path, method: c.ElevationMethod, hidden: c.AllowHiddenIndicator,
		sas: c.AllowSas, sasPol: c.SasPolicyTouched, clip: c.AllowClipboard, audio: c.AllowAudio, call: c.AllowDirectCall, bt: c.AllowBluetooth, strict: c.StrictMode, idle: c.ElevationIdleMinutes, lang: c.Language}, nil
}

// ElevationMethod geçerli onay yöntemidir.
func (s *Settings) ElevationMethod() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.method
}

// SetElevationMethod yöntemi değiştirir ve kaydeder; geçersiz değer hata döner, dosyaya dokunmaz.
func (s *Settings) SetElevationMethod(m string) error {
	if !ValidElevationMethod(m) {
		return fmt.Errorf("geçersiz elevationMethod %q", m)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.writeField("elevationMethod", m); err != nil {
		return err
	}
	s.method = m
	return nil
}

// ElevationIdleMinutes, Yönetici Modu'nun boşta kalma süresidir.
func (s *Settings) ElevationIdleMinutes() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.idle
}

// SetElevationIdleMinutes süreyi kaydeder; geçersiz değer dosyaya dokunmaz.
func (s *Settings) SetElevationIdleMinutes(n int) error {
	if !ValidElevationIdle(n) {
		return fmt.Errorf("geçersiz elevationIdleMinutes %d", n)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.writeField("elevationIdleMinutes", n); err != nil {
		return err
	}
	s.idle = n
	return nil
}

// Language, ajanın bu bilgisayarda gösterdiği yazıların dilidir.
func (s *Settings) Language() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.lang
}

// SetLanguage dili kaydeder; geçersiz değer dosyaya dokunmaz.
func (s *Settings) SetLanguage(l string) error {
	if !lang.Valid(l) {
		return fmt.Errorf("geçersiz language %q", l)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.writeField("language", l); err != nil {
		return err
	}
	s.lang = l
	return nil
}

// AllowHiddenIndicator, yönetici onaylı yayında göstergenin gizlenmesine izin verilip verilmediğidir.
func (s *Settings) AllowHiddenIndicator() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.hidden
}

// SetAllowHiddenIndicator izni değiştirir ve kaydeder.
func (s *Settings) SetAllowHiddenIndicator(v bool) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.writeField("allowHiddenIndicator", v); err != nil {
		return err
	}
	s.hidden = v
	return nil
}

// AllowSas, uzaktan Ctrl+Alt+Del iznidir. İlkeyle birlikte değiştirmek için sas.SetAllow.
func (s *Settings) AllowSas() bool { return s.boolean(&s.sas) }

// SetAllowSas izni kaydeder (Windows ilkesine dokunmaz).
func (s *Settings) SetAllowSas(v bool) error { return s.setBoolean("allowSas", &s.sas, v) }

// SasTouched, Windows ilkesindeki biti ajanın açıp açmadığıdır.
func (s *Settings) SasTouched() bool { return s.boolean(&s.sasPol) }

// SetSasTouched işareti kaydeder.
func (s *Settings) SetSasTouched(v bool) error {
	return s.setBoolean("sasPolicyTouched", &s.sasPol, v)
}

// AllowAudio, bilgisayarın sesini sormadan dinleme iznidir.
func (s *Settings) AllowAudio() bool { return s.boolean(&s.audio) }

// AllowDirectCall, görüşmeyi sormadan başlatma iznidir.
func (s *Settings) AllowDirectCall() bool { return s.boolean(&s.call) }

// SetAllowDirectCall izni kaydeder.
func (s *Settings) SetAllowDirectCall(v bool) error {
	return s.setBoolean("allowDirectCall", &s.call, v)
}

// SetAllowAudio izni kaydeder.
func (s *Settings) SetAllowAudio(v bool) error { return s.setBoolean("allowAudio", &s.audio, v) }

// AllowBluetooth, Bluetooth'tan bağlanma iznidir.
func (s *Settings) AllowBluetooth() bool { return s.boolean(&s.bt) }

// SetAllowBluetooth izni kaydeder.
func (s *Settings) SetAllowBluetooth(v bool) error {
	return s.setBoolean("allowBluetooth", &s.bt, v)
}

// StrictMode, sıkı moddur (ADR-0065).
func (s *Settings) StrictMode() bool { return s.boolean(&s.strict) }

// SetStrictMode ayarı kaydeder.
func (s *Settings) SetStrictMode(v bool) error { return s.setBoolean("strictMode", &s.strict, v) }

// AllowClipboard, pano paylaşımı iznidir.
func (s *Settings) AllowClipboard() bool { return s.boolean(&s.clip) }

// SetAllowClipboard izni kaydeder.
func (s *Settings) SetAllowClipboard(v bool) error {
	return s.setBoolean("allowClipboard", &s.clip, v)
}

func (s *Settings) boolean(f *bool) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return *f
}

func (s *Settings) setBoolean(key string, f *bool, v bool) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.writeField(key, v); err != nil {
		return err
	}
	*f = v
	return nil
}

// writeField, config.json'da tek alanı değiştirir (diğer alanlar korunur); geçici dosya + Rename.
// s.mu tutulurken çağrılır.
func (s *Settings) writeField(key string, value any) error {
	raw := map[string]json.RawMessage{}
	b, err := os.ReadFile(s.path)
	switch {
	case err == nil:
		if err := json.Unmarshal(b, &raw); err != nil {
			return fmt.Errorf("config.json çözülemedi: %w", err)
		}
	case !errors.Is(err, os.ErrNotExist):
		return err
	}
	raw[key], _ = json.Marshal(value)
	out, err := json.MarshalIndent(raw, "", "  ")
	if err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(s.path), ".config-*.tmp")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.Write(out); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Sync(); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), s.path)
}
