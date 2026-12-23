// Package input, giriş DataChannel'ı mesajlarını (protocol/README.md §10) ayrıştırır ve PC'ye
// uygular: normalize konum → monitör pikseli, W3C tuş kodu → VK/scancode, basılı tuş takibi.
package input

import (
	"bytes"
	"encoding/json"
	"math"
	"unicode/utf8"
)

// MaxMessage, bir giriş mesajının en büyük boyutudur.
const MaxMessage = 4096

// MaxText, `text` olayındaki en çok karakter sayısıdır.
const MaxText = 64

// Olay türleri (`t`).
const (
	TypeMove       = "move"
	TypeMoveBy     = "moveBy"
	TypeButton     = "button"
	TypeWheel      = "wheel"
	TypeKey        = "key"
	TypeText       = "text"
	TypeReleaseAll = "releaseAll"
)

// Event, ayrıştırılmış giriş olayıdır.
type Event struct {
	Type   string
	X, Y   float64 // move: 0–1 (sıkıştırılmış)
	B      string  // button: left|right|middle|back|forward
	Down   bool    // button, key
	DX, DY int     // wheel, moveBy (piksel)
	Code   string  // key: W3C KeyboardEvent.code (Keys'te var)
	S      string  // text
}

// Parse §10 kurallarıyla çözer; geçersiz mesajda false (sessizce yok sayılır).
func Parse(b []byte) (Event, bool) {
	if len(b) > MaxMessage {
		return Event{}, false
	}
	var m map[string]json.RawMessage
	if err := json.Unmarshal(b, &m); err != nil || m == nil {
		return Event{}, false
	}
	var e Event
	if !str(m["t"], &e.Type) {
		return Event{}, false
	}
	switch e.Type {
	case TypeMove:
		if !num(m["x"], &e.X) || !num(m["y"], &e.Y) {
			return Event{}, false
		}
		e.X, e.Y = clamp01(e.X), clamp01(e.Y)
	case TypeButton:
		if !str(m["b"], &e.B) || !boolean(m["down"], &e.Down) {
			return Event{}, false
		}
		switch e.B {
		case "left", "right", "middle", "back", "forward":
		default:
			return Event{}, false
		}
	case TypeWheel, TypeMoveBy:
		if !integer(m["dx"], &e.DX) || !integer(m["dy"], &e.DY) {
			return Event{}, false
		}
	case TypeKey:
		if !str(m["code"], &e.Code) || !boolean(m["down"], &e.Down) {
			return Event{}, false
		}
		if _, ok := Keys[e.Code]; !ok {
			return Event{}, false
		}
	case TypeText:
		if !str(m["s"], &e.S) || utf8.RuneCountInString(e.S) > MaxText {
			return Event{}, false
		}
	case TypeReleaseAll:
	default:
		return Event{}, false
	}
	return e, true
}

func str(r json.RawMessage, out *string) bool {
	return len(r) > 0 && r[0] == '"' && json.Unmarshal(r, out) == nil
}

func boolean(r json.RawMessage, out *bool) bool {
	return (bytes.Equal(r, []byte("true")) || bytes.Equal(r, []byte("false"))) && json.Unmarshal(r, out) == nil
}

func num(r json.RawMessage, out *float64) bool {
	if len(r) == 0 || !(r[0] == '-' || (r[0] >= '0' && r[0] <= '9')) {
		return false
	}
	return json.Unmarshal(r, out) == nil && !math.IsNaN(*out) && !math.IsInf(*out, 0)
}

func integer(r json.RawMessage, out *int) bool {
	var f float64
	if !num(r, &f) || f != math.Trunc(f) || math.Abs(f) > 1<<20 {
		return false
	}
	*out = int(f)
	return true
}

func clamp01(v float64) float64 {
	return math.Max(0, math.Min(1, v))
}
