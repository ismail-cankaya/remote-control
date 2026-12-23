// Package authz, ajanın tek yetki kapısıdır (ADR-0063): metotların seviyeleri ve hizmette
// tutulan Yönetici Modu oturumları.
package authz

// Level, bir metodun istediği yetkidir. Sıfır değer: listede yok, çalışmaz.
type Level int

const (
	Unlisted Level = iota
	Public         // eşleşmemiş bağlantı da çağırabilir
	Paired         // eşleşmiş kumanda
	Admin          // Yönetici Modu açık kumanda
)

// Policy, bir kanalın metot listesidir.
type Policy map[string]Level

// Add metotları seviyeye ekler; modüller kendi listelerini bununla kurar. Aynı metodun iki
// kez yazılması programlama hatasıdır.
func (p Policy) Add(l Level, methods ...string) Policy {
	for _, m := range methods {
		if _, dup := p[m]; dup {
			panic("authz: metot iki kez listelendi: " + m)
		}
		p[m] = l
	}
	return p
}
