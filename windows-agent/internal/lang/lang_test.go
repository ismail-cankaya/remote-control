package lang

import "testing"

func TestLanguage(t *testing.T) {
	t.Cleanup(func() { Set(Turkish) })
	if Code() != Turkish || T("Aç", "Open") != "Aç" {
		t.Fatal("varsayılan Türkçe olmalı")
	}
	Set(English)
	if Code() != English || T("Aç", "Open") != "Open" {
		t.Fatal("İngilizceye geçmedi")
	}
	Set("de")
	if Code() != Turkish || Valid("de") || !Valid(English) {
		t.Fatal("bilinmeyen dil Türkçe olmalı")
	}
}
