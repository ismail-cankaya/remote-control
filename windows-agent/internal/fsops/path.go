// Package fsops, telefondan gelen dosya işlemlerini (protocol/README.md §5.8)
// yol denetimiyle birlikte uygular: biçim kuralları, bağların çözülmesi ve
// yasak/salt okunur/izinli köklere göre karar (ADR-0023).
package fsops

import (
	"errors"
	"strings"
	"time"
	"unicode/utf16"
)

// Hatalar; sunucu bunları protokol kodlarına eşler.
var (
	ErrInvalidPath  = errors.New("fsops: geçersiz yol")
	ErrForbidden    = errors.New("fsops: yasak yol")
	ErrNotFound     = errors.New("fsops: bulunamadı")
	ErrExists       = errors.New("fsops: zaten var")
	ErrAccessDenied = errors.New("fsops: erişim reddedildi")
)

const (
	maxPathLen = 32767
	maxNameLen = 255 // NTFS sınırı UTF-16 birimidir, bayt değil: "ş" tek birimdir
)

// Options, dosya sisteminin sınırlarıdır. Yollar New'de çözülür.
type Options struct {
	// Forbidden altındaki her işlem reddedilir (ajanın veri klasörü).
	Forbidden []string
	// ReadOnly altında yalnız okuma serbesttir (ajanın kurulum klasörü).
	ReadOnly []string
	// Allowed boş değilse yalnız bu kökler altı erişilebilir (rc-testagent).
	Allowed []string
	// MaxEntries, List'in döndüğü en fazla girdi sayısı (0 → 10 000).
	MaxEntries int
	// MaxHits ve SearchTime, tek aramanın sınırlarıdır (0 → 500 sonuç, 20 sn).
	MaxHits    int
	SearchTime time.Duration
	// ProfileDir, kısayollar için etkin kullanıcının profil klasörü.
	ProfileDir func() (string, bool)
}

// Entry, protokoldeki "Girdi"dir.
type Entry struct {
	Name       string    `json:"name"`
	Type       string    `json:"type"` // file | dir | link
	LinkTarget *string   `json:"linkTarget"`
	Size       int64     `json:"size"`
	Modified   time.Time `json:"modified"`
	Hidden     bool      `json:"hidden"`
	ReadOnly   bool      `json:"readOnly"`
}

// Listing, fs.list sonucudur.
type Listing struct {
	Path      string  `json:"path"`
	Entries   []Entry `json:"entries"`
	Truncated bool    `json:"truncated"`
}

// Root, fs.roots girdisidir.
type Root struct {
	Path       string  `json:"path"`
	Label      string  `json:"label"`
	Kind       string  `json:"kind"`
	TotalBytes *uint64 `json:"totalBytes,omitempty"`
	FreeBytes  *uint64 `json:"freeBytes,omitempty"`
}

// cleanPath biçim kurallarını uygular ve `C:\a\b` biçimine getirir.
// Yalnız sürücü harfli mutlak yollar kabul edilir.
func cleanPath(p string) (string, error) {
	if p == "" || len(p) > maxPathLen || strings.ContainsRune(p, 0) {
		return "", ErrInvalidPath
	}
	p = strings.ReplaceAll(p, "/", `\`)
	if len(p) < 3 || !isDriveLetter(p[0]) || p[1] != ':' || p[2] != '\\' {
		return "", ErrInvalidPath // göreli, C:göreli, \kök, UNC, \\?\, \\.\
	}
	parts := strings.Split(p[3:], `\`)
	out := make([]string, 0, len(parts))
	for i, c := range parts {
		if c == "" {
			if i == len(parts)-1 { // sondaki ayırıcı
				continue
			}
			return "", ErrInvalidPath
		}
		if !validName(c) {
			return "", ErrInvalidPath
		}
		out = append(out, c)
	}
	return strings.ToUpper(p[:1]) + `:\` + strings.Join(out, `\`), nil
}

// validName tek bir yol bileşenini denetler: ".", "..", akış adı (":"),
// ayırıcılar ve Windows'un sessizce kırptığı sondaki nokta/boşluk reddedilir.
func validName(n string) bool {
	if n == "" || n == "." || n == ".." || len(utf16.Encode([]rune(n))) > maxNameLen {
		return false
	}
	if strings.ContainsAny(n, `\/:*?"<>|`) || strings.ContainsRune(n, 0) {
		return false
	}
	last := n[len(n)-1]
	return last != '.' && last != ' '
}

func isDriveLetter(c byte) bool { return c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' }

// under, p'nin root'un kendisi veya altı olup olmadığını büyük/küçük harf
// duyarsız söyler (her ikisi de temizlenmiş tam yol).
func under(p, root string) bool {
	root = strings.TrimSuffix(root, `\`)
	if len(p) < len(root) || !strings.EqualFold(p[:len(root)], root) {
		return false
	}
	return len(p) == len(root) || p[len(root)] == '\\'
}

func joinPath(dir, name string) string {
	if strings.HasSuffix(dir, `\`) {
		return dir + name
	}
	return dir + `\` + name
}
