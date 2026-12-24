package winlist

import "strings"

// Front, öndeki pencerenin uygulamasıdır.
type Front struct {
	AUMID   string // pencerenin bildirdiği kimlik; yüklü bir uygulamanınkiyle eşleşmiyorsa güvenilmez
	Package string // Windows'un verdiği paket kimliği; paketsizse ""
	Exe     string
}

// FileInfo, .exe'nin içindeki sürüm bilgisidir; dosyanın adı değişse de aynı kalır.
type FileInfo struct{ Company, Product, Original, Internal, Description string }

// Key programı dosya adından bağımsız tanır; yeterli bilgi yoksa "".
func (f FileInfo) Key() string {
	name := f.Original
	if name == "" {
		name = f.Internal
	}
	if name == "" {
		name = f.Description
	}
	parts := []string{f.Company, f.Product, name}
	for i, p := range parts {
		p = strings.Join(strings.Fields(strings.ToLower(strings.ToValidUTF8(p, ""))), " ")
		if r := []rune(p); len(r) > 60 {
			p = string(r[:60])
		}
		parts[i] = p
	}
	if parts[2] == "" {
		return ""
	}
	return "file:" + strings.Join(parts, "|")
}
