package input

import (
	"encoding/json"
	"maps"
	"os"
	"path/filepath"
	"testing"
)

// protocol/vectors/scan_codes.json, kumandanın scancode tablosuyla (rc_ui kScanCodes) ortaktır.
func TestScanCodesMatchVector(t *testing.T) {
	b, err := os.ReadFile(filepath.Join("..", "..", "..", "..", "protocol", "vectors", "scan_codes.json"))
	if err != nil {
		t.Fatal(err)
	}
	var want map[string]int
	if err := json.Unmarshal(b, &want); err != nil {
		t.Fatal(err)
	}
	got := map[string]int{}
	for code, k := range Keys {
		v := int(k.Scan)
		if k.Ext {
			v |= 0x100
		}
		got[code] = v
	}
	if !maps.Equal(got, want) {
		b, _ := json.MarshalIndent(got, "", "  ")
		t.Fatalf("tablo farklı; Go tablosu:\n%s", b)
	}
}
