// Package paths, ajanın makine genelindeki veri ve log klasörlerini belirler.
package paths

import (
	"errors"
	"os"
	"path/filepath"
)

const appDirName = "RemoteControl"

// DataDir, %ProgramData%\RemoteControl yolunu döner. ProgramData tanımsız veya boşsa hata verir.
func DataDir() (string, error) {
	base := os.Getenv("ProgramData")
	if base == "" {
		return "", errors.New("ProgramData ortam değişkeni tanımlı değil")
	}
	return filepath.Join(base, appDirName), nil
}

// LogDir, <DataDir>\logs yolunu döner.
func LogDir() (string, error) {
	dir, err := DataDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "logs"), nil
}
