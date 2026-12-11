package protocol

import (
	"os"
	"testing"
)

// FuzzDecode: çözülebilen her mesaj yeniden kodlanabilir ve yeniden çözülebilir; hiçbir girdi panik üretmez.
func FuzzDecode(f *testing.F) {
	for _, dir := range []string{"valid", "invalid"} {
		files, _ := globVectors(dir)
		for _, file := range files {
			b, err := os.ReadFile(file)
			if err == nil {
				f.Add(b)
			}
		}
	}
	f.Add([]byte(`{"id":1,"method":"a","params":{}}`))
	f.Fuzz(func(t *testing.T, raw []byte) {
		m, err := Decode(raw)
		if err != nil {
			return
		}
		enc, err := Encode(m)
		if err != nil {
			t.Fatalf("çözülen mesaj kodlanamadı: %v (%q)", err, raw)
		}
		if _, err := Decode(enc); err != nil {
			t.Fatalf("kodlanan mesaj çözülemedi: %v (%s)", err, enc)
		}
	})
}
