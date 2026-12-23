package transfer

import (
	"net/http"
	"net/http/httptest"
	"os"
	"testing"

	"golang.org/x/sys/windows"
)

// Başka programın kilitlediği dosya 403'tür: klasör indiren kumanda onu atlar (ADR-0057).
func TestWriteFsErrLockedFile(t *testing.T) {
	p := t.TempDir() + `\kilitli.pst`
	u, _ := windows.UTF16PtrFromString(p)
	h, err := windows.CreateFile(u, windows.GENERIC_WRITE, 0, nil, windows.CREATE_NEW, 0, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer windows.CloseHandle(h)
	_, err = os.Open(p)
	if err == nil {
		t.Fatal("kilitli dosya açıldı")
	}
	w := httptest.NewRecorder()
	writeFsErr(w, err)
	if w.Code != http.StatusForbidden {
		t.Errorf("durum = %d (%v)", w.Code, err)
	}
}
