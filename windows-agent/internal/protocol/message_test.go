package protocol

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"testing"
)

// Test çalışma dizini bu paketin klasörüdür; vektörler depo kökündeki protocol/ altında.
const vectorsDir = "../../../protocol/vectors"

type validVector struct {
	Description string          `json:"description"`
	Kind        string          `json:"kind"`
	Message     json.RawMessage `json:"message"`
	Canonical   json.RawMessage `json:"canonical"`
}

type invalidVector struct {
	Description string `json:"description"`
	Raw         string `json:"raw"`
}

func vectorFiles(t *testing.T, dir string) []string {
	t.Helper()
	files, err := filepath.Glob(filepath.Join(vectorsDir, dir, "*.json"))
	if err != nil {
		t.Fatal(err)
	}
	sort.Strings(files)
	return files
}

func readJSON(t *testing.T, path string, v any) {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(b, v); err != nil {
		t.Fatalf("%s: %v", path, err)
	}
}

// jsonEqual iki JSON metnini anlamca karşılaştırır (alan sırası önemsiz).
func jsonEqual(t *testing.T, a, b []byte) bool {
	t.Helper()
	var x, y any
	if err := json.Unmarshal(a, &x); err != nil {
		t.Fatalf("a çözülemedi: %v (%s)", err, a)
	}
	if err := json.Unmarshal(b, &y); err != nil {
		t.Fatalf("b çözülemedi: %v (%s)", err, b)
	}
	return reflect.DeepEqual(x, y)
}

func TestVersion(t *testing.T) {
	if Version != 1 {
		t.Fatalf("Version = %d, want 1", Version)
	}
}

func TestVectorCounts(t *testing.T) {
	if n := len(vectorFiles(t, "valid")); n != 9 {
		t.Errorf("valid vektör sayısı = %d, want 9", n)
	}
	if n := len(vectorFiles(t, "invalid")); n != 15 {
		t.Errorf("invalid vektör sayısı = %d, want 15", n)
	}
}

func TestValidVectors(t *testing.T) {
	for _, f := range vectorFiles(t, "valid") {
		t.Run(filepath.Base(f), func(t *testing.T) {
			var v validVector
			readJSON(t, f, &v)

			m, err := Decode(v.Message)
			if err != nil {
				t.Fatalf("Decode: %v", err)
			}
			if got := m.Kind.String(); got != v.Kind {
				t.Fatalf("Kind = %q, want %q", got, v.Kind)
			}

			want := v.Canonical
			if len(want) == 0 {
				want = v.Message
			}
			enc, err := Encode(m)
			if err != nil {
				t.Fatalf("Encode: %v", err)
			}
			if !jsonEqual(t, enc, want) {
				t.Fatalf("Encode = %s, want %s", enc, want)
			}

			m2, err := Decode(enc)
			if err != nil {
				t.Fatalf("gidiş-dönüş Decode: %v", err)
			}
			enc2, err := Encode(m2)
			if err != nil {
				t.Fatalf("gidiş-dönüş Encode: %v", err)
			}
			if !jsonEqual(t, enc2, want) {
				t.Fatalf("gidiş-dönüş = %s, want %s", enc2, want)
			}
		})
	}
}

func TestInvalidVectors(t *testing.T) {
	for _, f := range vectorFiles(t, "invalid") {
		t.Run(filepath.Base(f), func(t *testing.T) {
			var v invalidVector
			readJSON(t, f, &v)
			if _, err := Decode([]byte(v.Raw)); !errors.Is(err, ErrInvalidMessage) {
				t.Fatalf("Decode(%q) err = %v, want ErrInvalidMessage", v.Raw, err)
			}
		})
	}
}

func TestLargeIDExact(t *testing.T) {
	var v validVector
	readJSON(t, filepath.Join(vectorsDir, "valid", "large_id.json"), &v)
	m, err := Decode(v.Message)
	if err != nil {
		t.Fatal(err)
	}
	if m.ID != 9007199254740991 {
		t.Fatalf("ID = %d, want 9007199254740991", m.ID)
	}
}
