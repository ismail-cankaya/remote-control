// Package gamepad, telefonun PC'de oyun kolu olarak kullanılmasıdır (Faz 13, ADR-0040):
// ikili kol durumu, görüntüsüz WebRTC eşi, sürücü arka uçları ve yönetici.
package gamepad

import "encoding/binary"

// Tel biçimi (protocol/README.md §11). Hepsi küçük uçlu.
const (
	wireVersion = 1
	typeReport  = 1 // telefon → PC
	typeRumble  = 2 // PC → telefon

	reportLen = 18
	rumbleLen = 4
)

// Düğme bitleri XInput ile aynıdır; sanal kola değişmeden verilir.
const (
	ButtonUp uint16 = 1 << iota
	ButtonDown
	ButtonLeft
	ButtonRight
	ButtonStart
	ButtonBack
	ButtonL3
	ButtonR3
	ButtonLB
	ButtonRB
	ButtonGuide
	buttonReserved
	ButtonA
	ButtonB
	ButtonX
	ButtonY
)

// Report, kolun tam durumudur. Çubuklarda yukarı ve sağ artıdır.
type Report struct {
	Buttons        uint16
	LT, RT         uint8
	LX, LY, RX, RY int16
}

// Rumble, oyunun istediği titreşimdir (büyük motor: düşük, küçük motor: yüksek frekans).
type Rumble struct{ Large, Small uint8 }

// parseReport sürümü, türü ve uzunluğu denetler; uymayan mesaj yok sayılır.
func parseReport(b []byte) (seq uint32, r Report, ok bool) {
	if len(b) != reportLen || b[0] != wireVersion || b[1] != typeReport {
		return 0, Report{}, false
	}
	le := binary.LittleEndian
	return le.Uint32(b[2:]), Report{
		Buttons: le.Uint16(b[6:]) &^ buttonReserved,
		LT:      b[8],
		RT:      b[9],
		LX:      int16(le.Uint16(b[10:])),
		LY:      int16(le.Uint16(b[12:])),
		RX:      int16(le.Uint16(b[14:])),
		RY:      int16(le.Uint16(b[16:])),
	}, true
}

func encodeRumble(r Rumble) []byte { return []byte{wireVersion, typeRumble, r.Large, r.Small} }

// newer, seq'in last'tan sonra gönderildiğidir; sayaç başa dönebilir.
func newer(seq, last uint32) bool { return int32(seq-last) > 0 }
