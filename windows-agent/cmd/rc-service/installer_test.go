package main

import (
	"os"
	"regexp"
	"strings"
	"testing"
)

// Kurulum ekranındaki eklenti görevleri (ADR-0100): varsayılan işaretli, uygulama içinden sessiz
// güncellemede yok, komutları rc-service'te var.
func TestInstallerPlugins(t *testing.T) {
	raw, err := os.ReadFile("../../../installer/remote-control.iss")
	if err != nil {
		t.Fatal(err)
	}
	iss := string(raw)
	for task, cmd := range map[string]string{
		"digitalbalance": "install-digital-balance",
		"networkguard":   "install-network-guard",
	} {
		line := regexp.MustCompile(`(?m)^Name: "` + task + `";.*$`).FindString(iss)
		if line == "" || strings.Contains(line, "Flags:") || !strings.Contains(line, "Check: not IsAppUpdate") {
			t.Errorf("%s görevi: %q", task, line)
		}
		if !regexp.MustCompile(`InstallPlugin\('` + task + `', '[^']+', '` + cmd + `'\)`).MatchString(iss) {
			t.Errorf("%s çağrılmıyor", cmd)
		}
		if !strings.Contains(usage, "\n  "+cmd+"\n") {
			t.Errorf("rc-service %s komutunu tanımıyor", cmd)
		}
	}
}
