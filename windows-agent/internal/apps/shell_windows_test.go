//go:build windows

package apps

import (
	"bytes"
	"context"
	"image/png"
	"os"
	"path/filepath"
	"testing"
	"unsafe"

	"remotecontrol/windows-agent/internal/shellcom"
)

func TestYapıBoyutları(t *testing.T) {
	if s := unsafe.Sizeof(shellExecuteInfo{}); s != 112 {
		t.Fatalf("SHELLEXECUTEINFOW = %d", s)
	}
	if s := unsafe.Sizeof(bitmapInfoHeader{}); s != 40 {
		t.Fatalf("BITMAPINFOHEADER = %d", s)
	}
	if s := unsafe.Sizeof(gdiBitmap{}); s != 32 {
		t.Fatalf("BITMAP = %d", s)
	}
}

func TestEncodeBGRA(t *testing.T) {
	b, err := encodeBGRA([]byte{0, 0, 128, 128, 10, 20, 30, 0}, 2, 1)
	if err != nil {
		t.Fatal(err)
	}
	img, err := png.Decode(bytes.NewReader(b))
	if err != nil {
		t.Fatal(err)
	}
	if r, _, _, a := img.At(0, 0).RGBA(); r>>8 != 128 || a>>8 != 128 {
		t.Fatalf("yarı saydam kırmızı bozuldu: %d %d", r>>8, a>>8)
	}
	b, _ = encodeBGRA([]byte{10, 20, 30, 0}, 1, 1)
	img, _ = png.Decode(bytes.NewReader(b))
	if r, _, _, a := img.At(0, 0).RGBA(); r>>8 != 30 || a>>8 != 255 {
		t.Fatal("saydamlık bilgisi olmayan simge opak olmalı")
	}
}

// Wine'da AppsFolder yoktur; gerçek Windows'ta en az bir uygulama beklenir.
func TestStartMenuCanlı(t *testing.T) {
	list, err := StartMenu{}.List(context.Background())
	if err != nil {
		t.Skipf("AppsFolder okunamadı: %v", err)
	}
	t.Logf("%d uygulama", len(list))
	for _, a := range list {
		if a.ID == "" || a.Name == "" || a.Open == "" {
			t.Fatalf("eksik kayıt: %+v", a)
		}
	}
}

func TestIconCanlı(t *testing.T) {
	exe := filepath.Join(os.Getenv("SystemRoot"), "System32", "notepad.exe")
	var b []byte
	var err error
	shellcom.RunSTA(func() { b, err = Icon(App{ID: "epic:x", Source: SourceEpic, Icon: exe}) })
	if err != nil {
		t.Skipf("simge alınamadı: %v", err)
	}
	img, err := png.Decode(bytes.NewReader(b))
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("simge %v, %d bayt", img.Bounds(), len(b))
	if d := img.Bounds().Dx(); d == 0 || d > IconSize {
		t.Fatalf("genişlik = %d", d)
	}
}
