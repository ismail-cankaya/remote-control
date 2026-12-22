package input

import (
	"errors"
	"slices"
	"testing"
)

type comboInj struct {
	fakeInj
	failAt int // bu sıradaki basma hata verir (0: hiç)
	downs  int
	events []int // +VK basıldı, -VK bırakıldı
}

func (c *comboInj) Key(vk, _ uint16, _, down bool) error {
	if down {
		c.downs++
		if c.downs == c.failAt {
			return errors.New("engellendi")
		}
		c.events = append(c.events, int(vk))
	} else {
		c.events = append(c.events, -int(vk))
	}
	return nil
}

func TestComboPressesInOrderAndReleasesReversed(t *testing.T) {
	inj := &comboInj{}
	if err := Combo(inj, []string{"ControlLeft", "ShiftLeft", "KeyS"}); err != nil {
		t.Fatal(err)
	}
	if want := []int{0xA2, 0xA0, 'S', -'S', -0xA0, -0xA2}; !slices.Equal(inj.events, want) {
		t.Errorf("olaylar = %v, want %v", inj.events, want)
	}
}

func TestComboReleasesAfterFailure(t *testing.T) {
	inj := &comboInj{failAt: 2}
	if err := Combo(inj, []string{"ControlLeft", "KeyC"}); err == nil {
		t.Fatal("hata bekleniyordu")
	}
	if want := []int{0xA2, -0xA2}; !slices.Equal(inj.events, want) {
		t.Errorf("olaylar = %v, want %v", inj.events, want)
	}
}

func TestComboRejectsInvalid(t *testing.T) {
	for _, codes := range [][]string{nil, {"Yok"}, {"KeyA", "KeyA"},
		{"ControlLeft", "ShiftLeft", "AltLeft", "MetaLeft", "KeyA"}} {
		inj := &comboInj{}
		if err := Combo(inj, codes); !errors.Is(err, ErrCombo) || len(inj.events) != 0 {
			t.Errorf("%v: err=%v olaylar=%v", codes, err, inj.events)
		}
	}
}
