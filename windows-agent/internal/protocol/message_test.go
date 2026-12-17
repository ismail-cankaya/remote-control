package protocol

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strings"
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

func globVectors(dir string) ([]string, error) {
	return filepath.Glob(filepath.Join(vectorsDir, dir, "*.json"))
}

func vectorFiles(t *testing.T, dir string) []string {
	t.Helper()
	files, err := globVectors(dir)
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
	// UseNumber: 2^53 üstü sayılar float64'e yuvarlanıp yanlışlıkla eşit sayılmasın.
	parse := func(name string, raw []byte) any {
		dec := json.NewDecoder(bytes.NewReader(raw))
		dec.UseNumber()
		var v any
		if err := dec.Decode(&v); err != nil {
			t.Fatalf("%s çözülemedi: %v (%s)", name, err, raw)
		}
		return v
	}
	return reflect.DeepEqual(parse("a", a), parse("b", b))
}

func TestVersion(t *testing.T) {
	if Version != 1 {
		t.Fatalf("Version = %d, want 1", Version)
	}
}

func TestVectorCounts(t *testing.T) {
	if n := len(vectorFiles(t, "valid")); n != 40 {
		t.Errorf("valid vektör sayısı = %d, want 40", n)
	}
	if n := len(vectorFiles(t, "invalid")); n != 21 {
		t.Errorf("invalid vektör sayısı = %d, want 21", n)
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

func TestEncodeRejectsInvalid(t *testing.T) {
	cases := map[string]Message{
		"negatif id":       {Kind: KindRequest, ID: -5, Method: "a"},
		"id 2^53":          {Kind: KindRequest, ID: maxID + 1, Method: "a"},
		"boş method":       {Kind: KindRequest, ID: 1},
		"params dizi":      {Kind: KindRequest, ID: 1, Method: "a", Params: json.RawMessage("[1]")},
		"params null":      {Kind: KindRequest, ID: 1, Method: "a", Params: json.RawMessage("null")},
		"boş event":        {Kind: KindEvent},
		"event data sayı":  {Kind: KindEvent, Event: "e", Data: json.RawMessage("5")},
		"yanıt negatif id": {Kind: KindResponse, ID: -1},
		"geçersiz result":  {Kind: KindResponse, ID: 1, Result: json.RawMessage("{")},
		"hata kodu boş":    {Kind: KindError, ID: 1, Error: &Error{Message: "x"}},
	}
	for name, m := range cases {
		t.Run(name, func(t *testing.T) {
			if _, err := Encode(m); !errors.Is(err, ErrInvalidMessage) {
				t.Fatalf("Encode err = %v, want ErrInvalidMessage", err)
			}
		})
	}
}

func TestErrorDataNullOmitted(t *testing.T) {
	m, err := Decode([]byte(`{"id":1,"error":{"code":"internal","message":"x","data":null}}`))
	if err != nil {
		t.Fatal(err)
	}
	enc, err := Encode(m)
	if err != nil {
		t.Fatal(err)
	}
	if !jsonEqual(t, enc, []byte(`{"id":1,"error":{"code":"internal","message":"x"}}`)) {
		t.Fatalf("Encode = %s", enc)
	}
}

func TestDepthCheckIgnoresBracketsInStrings(t *testing.T) {
	raw := []byte(`{"id":1,"method":"a","params":{"s":"` + strings.Repeat("[{", 100) + `\"]"}}`)
	if _, err := Decode(raw); err != nil {
		t.Fatalf("dize içindeki parantezler sayılmamalı: %v", err)
	}
}

func TestErrorImplementsError(t *testing.T) {
	var err error = &Error{Code: CodeUnavailable, Message: "Oturum açık değil"}
	if err.Error() != "unavailable: Oturum açık değil" {
		t.Errorf("Error() = %q", err.Error())
	}
}
