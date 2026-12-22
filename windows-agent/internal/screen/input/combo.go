package input

import (
	"errors"
	"slices"
)

// MaxComboKeys, tek seferde basılan en çok tuş sayısıdır (Ctrl+Shift+Alt+tuş).
const MaxComboKeys = 4

// ErrCombo, tuş bileşiminin geçersiz olduğunu söyler.
var ErrCombo = errors.New("input: geçersiz tuş bileşimi")

// Combo tuşları sırayla basar ve ters sırayla bırakır. Basma yarıda kalırsa da basılanlar
// bırakılır; PC'de takılı tuş kalmaz.
func Combo(inj Injector, codes []string) error {
	if len(codes) == 0 || len(codes) > MaxComboKeys {
		return ErrCombo
	}
	keys := make([]Key, len(codes))
	for i, c := range codes {
		k, ok := Keys[c]
		if !ok || slices.Contains(codes[:i], c) {
			return ErrCombo
		}
		keys[i] = k
	}
	var errs []error
	down := 0
	for ; down < len(keys); down++ {
		k := keys[down]
		if err := inj.Key(k.VK, k.Scan, k.Ext, true); err != nil {
			errs = append(errs, err)
			break
		}
	}
	for i := down - 1; i >= 0; i-- {
		k := keys[i]
		if err := inj.Key(k.VK, k.Scan, k.Ext, false); err != nil {
			errs = append(errs, err)
		}
	}
	return errors.Join(errs...)
}
