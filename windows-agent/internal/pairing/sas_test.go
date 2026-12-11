package pairing

import (
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

type sasVector struct {
	Description string `json:"description"`
	Na          string `json:"na"`
	Nc          string `json:"nc"`
	Fingerprint string `json:"fingerprint"`
	ClientID    string `json:"clientId"`
	Commitment  string `json:"commitment"`
	SAS         string `json:"sas"`
}

func loadSASVectors(t *testing.T) []sasVector {
	t.Helper()
	files, err := filepath.Glob("../../../protocol/vectors/sas/*.json")
	if err != nil || len(files) != 3 {
		t.Fatalf("sas vektörleri: %v, %d dosya (3 bekleniyor)", err, len(files))
	}
	var out []sasVector
	for _, f := range files {
		b, err := os.ReadFile(f)
		if err != nil {
			t.Fatal(err)
		}
		var v sasVector
		if err := json.Unmarshal(b, &v); err != nil {
			t.Fatal(err)
		}
		out = append(out, v)
	}
	return out
}

func mustHex(t *testing.T, s string) []byte {
	t.Helper()
	b, err := hex.DecodeString(s)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func TestCommitmentVectors(t *testing.T) {
	for _, v := range loadSASVectors(t) {
		c := Commitment(mustHex(t, v.Na))
		if got := hex.EncodeToString(c[:]); got != v.Commitment {
			t.Errorf("%s: commitment = %s, want %s", v.Description, got, v.Commitment)
		}
	}
}

func TestSASVectors(t *testing.T) {
	for _, v := range loadSASVectors(t) {
		var fp [32]byte
		copy(fp[:], mustHex(t, v.Fingerprint))
		if got := SAS(mustHex(t, v.Na), mustHex(t, v.Nc), fp, v.ClientID); got != v.SAS {
			t.Errorf("%s: SAS = %s, want %s", v.Description, got, v.SAS)
		}
	}
}
