// Package config, %ProgramData%\RemoteControl\config.json ayarlarını okur.
package config

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
)

const (
	DefaultPort      = 47800
	DefaultAdminPort = 47801
)

// Config, ajanın ayarlarıdır. Dosyada olmayan alan varsayılanını alır.
type Config struct {
	Port      int `json:"port"`
	AdminPort int `json:"adminPort"`
}

// Load, path'i okur; dosya yoksa varsayılanlar. Geçersiz port veya eşit portlar hatadır.
func Load(path string) (Config, error) {
	c := Config{Port: DefaultPort, AdminPort: DefaultAdminPort}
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
	if c.Port == c.AdminPort {
		return Config{}, fmt.Errorf("config.json: port ve adminPort aynı olamaz (%d)", c.Port)
	}
	return c, nil
}
