package paths

import "testing"

func TestDataDir(t *testing.T) {
	t.Setenv("ProgramData", `C:\PD`)
	got, err := DataDir()
	if err != nil {
		t.Fatal(err)
	}
	if want := `C:\PD\RemoteControl`; got != want {
		t.Fatalf("DataDir() = %q, want %q", got, want)
	}
	logs, err := LogDir()
	if err != nil {
		t.Fatal(err)
	}
	if want := `C:\PD\RemoteControl\logs`; logs != want {
		t.Fatalf("LogDir() = %q, want %q", logs, want)
	}
}

func TestDataDirUnicode(t *testing.T) {
	t.Setenv("ProgramData", `C:\Veri Ğüşıöç`)
	got, err := DataDir()
	if err != nil {
		t.Fatal(err)
	}
	if want := `C:\Veri Ğüşıöç\RemoteControl`; got != want {
		t.Fatalf("DataDir() = %q, want %q", got, want)
	}
}

func TestDataDirEmpty(t *testing.T) {
	t.Setenv("ProgramData", "")
	if _, err := DataDir(); err == nil {
		t.Fatal("ProgramData boşken hata bekleniyordu")
	}
}
