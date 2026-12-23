package input

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

type fakeInj struct{ log []string }

func (f *fakeInj) Move(x, y int) error {
	f.log = append(f.log, fmt.Sprintf("move %d,%d", x, y))
	return nil
}
func (f *fakeInj) Button(b string, down bool) error {
	f.log = append(f.log, fmt.Sprintf("button %s %v", b, down))
	return nil
}
func (f *fakeInj) MoveBy(dx, dy int) error {
	f.log = append(f.log, fmt.Sprintf("moveBy %d,%d", dx, dy))
	return nil
}
func (f *fakeInj) Wheel(dx, dy int) error {
	f.log = append(f.log, fmt.Sprintf("wheel %d,%d", dx, dy))
	return nil
}
func (f *fakeInj) Key(vk, scan uint16, ext, down bool) error {
	f.log = append(f.log, fmt.Sprintf("key %#x %#x %v %v", vk, scan, ext, down))
	return nil
}
func (f *fakeInj) Text(s string) error { f.log = append(f.log, "text "+s); return nil }

func vectorDir(t *testing.T, sub string) []string {
	t.Helper()
	files, err := filepath.Glob(filepath.Join("..", "..", "..", "..", "protocol", "vectors", sub, "*.json"))
	if err != nil || len(files) == 0 {
		t.Fatalf("vektör yok: %s (%v)", sub, err)
	}
	return files
}

func TestParseRejectsGarbage(t *testing.T) {
	for _, f := range vectorDir(t, "input") {
		var v struct {
			Message json.RawMessage `json:"message"`
		}
		b, _ := os.ReadFile(f)
		if err := json.Unmarshal(b, &v); err != nil {
			t.Fatal(err)
		}
		if _, ok := Parse(v.Message); !ok {
			t.Errorf("%s: geçerli vektör reddedildi", filepath.Base(f))
		}
	}
	for _, f := range vectorDir(t, filepath.Join("input", "invalid")) {
		var v struct {
			Raw string `json:"raw"`
		}
		b, _ := os.ReadFile(f)
		if err := json.Unmarshal(b, &v); err != nil {
			t.Fatal(err)
		}
		if e, ok := Parse([]byte(v.Raw)); ok {
			t.Errorf("%s: geçersiz vektör kabul edildi: %+v", filepath.Base(f), e)
		}
	}
}

func TestParseFields(t *testing.T) {
	e, ok := Parse([]byte(`{"t":"move","x":1.7,"y":-0.2}`))
	if !ok || e.Type != TypeMove || e.X != 1 || e.Y != 0 {
		t.Fatalf("move = %+v %v", e, ok)
	}
	e, ok = Parse([]byte(`{"t":"wheel","dx":-120,"dy":240}`))
	if !ok || e.DX != -120 || e.DY != 240 {
		t.Fatalf("wheel = %+v %v", e, ok)
	}
	if _, ok := Parse([]byte(`{"t":"wheel","dx":1.5,"dy":0}`)); ok {
		t.Fatal("ondalıklı tekerlek kabul edildi")
	}
	e, ok = Parse([]byte(`{"t":"text","s":"ğüş"}`))
	if !ok || e.S != "ğüş" {
		t.Fatalf("text = %+v %v", e, ok)
	}
}

func TestMoveMapsToMonitorPixels(t *testing.T) {
	inj := &fakeInj{}
	m := NewMapper(inj, func() Monitor { return Monitor{X: -1920, Y: 0, W: 1920, H: 1080} })
	_ = m.Apply(Event{Type: TypeMove, X: 0.5, Y: 0.5})
	_ = m.Apply(Event{Type: TypeMove, X: 1.2, Y: 0})
	_ = m.Apply(Event{Type: TypeMove, X: 0, Y: 1})
	want := []string{"move -960,540", "move -1,0", "move -1920,1079"}
	if !slices.Equal(inj.log, want) {
		t.Fatalf("log = %v, want %v", inj.log, want)
	}
}

func TestKeyTableExtended(t *testing.T) {
	cases := map[string]bool{"ArrowLeft": true, "Numpad4": false, "AltRight": true, "AltLeft": false, "NumpadEnter": true, "Enter": false, "MetaLeft": true, "Delete": true}
	for code, ext := range cases {
		k, ok := Keys[code]
		if !ok {
			t.Errorf("%s yok", code)
			continue
		}
		if k.Ext != ext {
			t.Errorf("%s ext = %v, want %v", code, k.Ext, ext)
		}
		if k.Scan == 0 || k.VK == 0 {
			t.Errorf("%s = %+v", code, k)
		}
	}
	required := []string{"KeyA", "KeyZ", "Digit0", "Digit9", "F1", "F12", "F13", "F24", "Home", "End", "PageUp", "PageDown", "Insert",
		"Escape", "Tab", "CapsLock", "Backspace", "Space", "ControlLeft", "ControlRight", "ShiftLeft", "ShiftRight", "MetaRight",
		"ContextMenu", "PrintScreen", "Minus", "Equal", "BracketLeft", "BracketRight", "Backslash", "Semicolon", "Quote", "Backquote",
		"Comma", "Period", "Slash", "IntlBackslash", "Numpad0", "Numpad9", "NumpadAdd", "NumpadSubtract", "NumpadMultiply",
		"NumpadDivide", "NumpadDecimal", "NumLock", "ArrowUp", "ArrowDown", "ArrowRight"}
	for _, c := range required {
		if _, ok := Keys[c]; !ok {
			t.Errorf("%s tabloda yok", c)
		}
	}
	if k := Keys["KeyA"]; k.VK != 'A' || k.Scan != 0x1E {
		t.Errorf("KeyA = %+v", k)
	}
}

func TestReleaseAllReleasesHeldInReverse(t *testing.T) {
	inj := &fakeInj{}
	m := NewMapper(inj, func() Monitor { return Monitor{W: 100, H: 100} })
	_ = m.Apply(Event{Type: TypeKey, Code: "ControlLeft", Down: true})
	_ = m.Apply(Event{Type: TypeKey, Code: "ShiftLeft", Down: true})
	_ = m.Apply(Event{Type: TypeButton, B: "left", Down: true})
	inj.log = nil
	m.ReleaseAll()
	want := []string{"button left false", "key 0xa0 0x2a false false", "key 0xa2 0x1d false false"}
	if !slices.Equal(inj.log, want) {
		t.Fatalf("log = %v, want %v", inj.log, want)
	}
	inj.log = nil
	m.ReleaseAll()
	if len(inj.log) != 0 {
		t.Fatalf("ikinci ReleaseAll = %v", inj.log)
	}
	// releaseAll olayı da aynı işi yapar.
	_ = m.Apply(Event{Type: TypeKey, Code: "KeyA", Down: true})
	inj.log = nil
	_ = m.Apply(Event{Type: TypeReleaseAll})
	if !slices.Equal(inj.log, []string{"key 0x41 0x1e false false"}) {
		t.Fatalf("releaseAll = %v", inj.log)
	}
}

func TestDuplicateUpIgnored(t *testing.T) {
	inj := &fakeInj{}
	m := NewMapper(inj, func() Monitor { return Monitor{W: 100, H: 100} })
	_ = m.Apply(Event{Type: TypeKey, Code: "KeyA", Down: false})
	_ = m.Apply(Event{Type: TypeButton, B: "right", Down: false})
	if len(inj.log) != 0 {
		t.Fatalf("basılı olmayanın bırakılması uygulandı: %v", inj.log)
	}
	_ = m.Apply(Event{Type: TypeKey, Code: "KeyA", Down: true})
	_ = m.Apply(Event{Type: TypeKey, Code: "KeyA", Down: true}) // tekrar (otomatik yineleme)
	_ = m.Apply(Event{Type: TypeKey, Code: "KeyA", Down: false})
	_ = m.Apply(Event{Type: TypeKey, Code: "KeyA", Down: false})
	if n := strings.Count(strings.Join(inj.log, "|"), "false false"); n != 1 {
		t.Fatalf("bırakma sayısı = %d (%v)", n, inj.log)
	}
	inj.log = nil
	m.ReleaseAll()
	if len(inj.log) != 0 {
		t.Fatalf("ReleaseAll = %v", inj.log)
	}
}

func TestBlockedWhenNotAllowed(t *testing.T) {
	inj := &fakeInj{}
	m := NewMapper(inj, func() Monitor { return Monitor{W: 100, H: 100} })
	_ = m.Apply(Event{Type: TypeKey, Code: "ControlLeft", Down: true})
	allow := false
	m.Allow = func(Event) bool { return allow }
	inj.log = nil
	_ = m.Apply(Event{Type: TypeMove, X: 0.5, Y: 0.5})
	_ = m.Apply(Event{Type: TypeText, S: "x"})
	if len(inj.log) != 0 || !m.Blocked() {
		t.Fatalf("engellenmedi: %v blocked=%v", inj.log, m.Blocked())
	}
	// Basılı tuşun bırakılması engellenmez (takılı kalmasın).
	_ = m.Apply(Event{Type: TypeKey, Code: "ControlLeft", Down: false})
	if !slices.Equal(inj.log, []string{"key 0xa2 0x1d false false"}) {
		t.Fatalf("bırakma = %v", inj.log)
	}
	allow = true
	inj.log = nil
	_ = m.Apply(Event{Type: TypeMove, X: 0, Y: 0})
	if len(inj.log) != 1 || m.Blocked() {
		t.Fatalf("izin sonrası: %v blocked=%v", inj.log, m.Blocked())
	}
}

func TestTextLimited(t *testing.T) {
	s64 := strings.Repeat("ğ", 64)
	if _, ok := Parse([]byte(`{"t":"text","s":"` + s64 + `"}`)); !ok {
		t.Fatal("64 karakter reddedildi")
	}
	if _, ok := Parse([]byte(`{"t":"text","s":"` + s64 + `a"}`)); ok {
		t.Fatal("65 karakter kabul edildi")
	}
}

// failInj, Button çağrılarında hata verir.
type failInj struct{ fakeInj }

func (f *failInj) Button(b string, down bool) error {
	_ = f.fakeInj.Button(b, down)
	return fmt.Errorf("SendInput reddetti")
}

func TestReleaseAllReturnsInjectionErrors(t *testing.T) {
	inj := &failInj{}
	m := NewMapper(inj, func() Monitor { return Monitor{W: 100, H: 100} })
	_ = m.Apply(Event{Type: TypeButton, B: "left", Down: true})
	_ = m.Apply(Event{Type: TypeKey, Code: "ShiftLeft", Down: true})
	err := m.ReleaseAll()
	if err == nil || !strings.Contains(err.Error(), "button:left") {
		t.Fatalf("ReleaseAll hatası = %v", err)
	}
}

func TestLastTargetIsLastMovePixel(t *testing.T) {
	m := NewMapper(&fakeInj{}, func() Monitor { return Monitor{X: -1280, Y: 0, W: 1281, H: 1025} })
	if _, _, ok := m.LastTarget(); ok {
		t.Fatal("hareket yokken hedef var")
	}
	_ = m.Apply(Event{Type: TypeMove, X: 0.5, Y: 1})
	if x, y, ok := m.LastTarget(); !ok || x != -640 || y != 1024 {
		t.Fatalf("LastTarget = %d,%d,%v", x, y, ok)
	}
}

func TestParseSideButtons(t *testing.T) {
	for _, f := range vectorDir(t, filepath.Join("input", "windows")) {
		var v struct {
			Message json.RawMessage `json:"message"`
		}
		b, _ := os.ReadFile(f)
		if err := json.Unmarshal(b, &v); err != nil {
			t.Fatal(err)
		}
		if _, ok := Parse(v.Message); !ok {
			t.Errorf("%s: geçerli vektör reddedildi", filepath.Base(f))
		}
	}
	for _, b := range []string{"back", "forward"} {
		e, ok := Parse([]byte(`{"t":"button","b":"` + b + `","down":true}`))
		if !ok || e.B != b || !e.Down {
			t.Errorf("%s = %+v %v", b, e, ok)
		}
	}
	if _, ok := Parse([]byte(`{"t":"button","b":"x1","down":true}`)); ok {
		t.Error("tanınmayan düğme kabul edildi")
	}
}
