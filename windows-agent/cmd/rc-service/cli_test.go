package main

import (
	"strings"
	"testing"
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
