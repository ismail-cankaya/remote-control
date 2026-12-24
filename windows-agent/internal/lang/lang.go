// Package lang, ajanın bu bilgisayarda gösterdiği yazıların dilidir (ADR-0093). Günlükler,
// protokol hataları ve komut satırı Türkçe kalır.
package lang

import "sync/atomic"

const (
	Turkish = "tr"
	English = "en"
)

var english atomic.Bool

// Valid dil adını denetler.
func Valid(code string) bool { return code == Turkish || code == English }

// Set süreçte gösterilecek dili değiştirir; bilinmeyen dil Türkçedir.
func Set(code string) { english.Store(code == English) }

// Code süreçteki dildir.
func Code() string { return T(Turkish, English) }

// T yazının seçili dildekisini verir.
func T(tr, en string) string {
	if english.Load() {
		return en
	}
	return tr
}
