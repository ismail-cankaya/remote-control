package main

import (
	"strings"
	"testing"

	"path/filepath"

	"remotecontrol/windows-agent/internal/config"
)

func TestParseCommand(t *testing.T) {
	tests := []struct {
		args []string
		want command
	}{
		{[]string{"install"}, cmdInstall},
		{[]string{"uninstall"}, cmdUninstall},
		{[]string{"run"}, cmdRun},
		{[]string{"debug"}, cmdDebug},
		{[]string{"version"}, cmdVersion},
		{[]string{"--version"}, cmdVersion},
	}
	for _, tt := range tests {
		got, err := parseCommand(tt.args)
		if err != nil {
			t.Errorf("parseCommand(%q) err = %v", tt.args, err)
			continue
		}
		if got != tt.want {
			t.Errorf("parseCommand(%q) = %q, want %q", tt.args, got, tt.want)
		}
	}
}

func TestParseCommandEmpty(t *testing.T) {
	_, err := parseCommand(nil)
	if err == nil || !strings.Contains(err.Error(), "kullanım") {
		t.Fatalf("err = %v, want kullanım mesajı", err)
	}
}

func TestParseCommandUnknown(t *testing.T) {
	_, err := parseCommand([]string{"foo"})
	if err == nil || !strings.Contains(err.Error(), "bilinmeyen komut: foo") {
		t.Fatalf("err = %v, want 'bilinmeyen komut: foo'", err)
	}
}

func TestApprovalCommand(t *testing.T) {
	for _, bad := range [][]string{{"approval"}, {"approval", "yok"}, {"approval", "prompt", "x"}} {
		if _, err := parseCommand(bad); err == nil {
			t.Errorf("%v kabul edildi", bad)
		}
	}
	if c, err := parseCommand([]string{"approval", "prompt"}); err != nil || c != cmdApproval {
		t.Fatalf("%v %v", c, err)
	}
	path := filepath.Join(t.TempDir(), "config.json")
	if err := setApproval(path, "prompt"); err != nil {
		t.Fatal(err)
	}
	if c, err := config.Load(path); err != nil || c.ElevationMethod != "prompt" {
		t.Fatalf("%+v %v", c, err)
	}
}
