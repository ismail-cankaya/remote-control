package service

import (
	"fmt"
	"os/exec"
	"strconv"
)

// FirewallRuleName, install'ın eklediği gelen kuralın adıdır.
const FirewallRuleName = "Remote Control Agent"

// firewallArgs, netsh argümanlarını üretir. Kural yalnız Private profilde açıktır
// (ortak ağlarda — kafe, otel — ajan dışarıdan erişilemez).
func firewallArgs(op string, port int, exe string) []string {
	if op == "delete" {
		return []string{"advfirewall", "firewall", "delete", "rule", "name=" + FirewallRuleName}
	}
	return []string{"advfirewall", "firewall", "add", "rule", "name=" + FirewallRuleName,
		"dir=in", "action=allow", "protocol=TCP", "localport=" + strconv.Itoa(port),
		"profile=private", "program=" + exe, "enable=yes"}
}

// firewallUDPArgs, WebRTC ekran yayını için aynı adlı UDP kuralıdır (Faz 5). pion geçici
// portlar kullandığından port sınırı yok; kural yalnız servis programına ve Private profile açık.
// Aynı ad, "delete" ile iki kuralın birlikte silinmesini sağlar.
func firewallUDPArgs(exe string) []string {
	return []string{"advfirewall", "firewall", "add", "rule", "name=" + FirewallRuleName,
		"dir=in", "action=allow", "protocol=UDP", "profile=private", "program=" + exe, "enable=yes"}
}

func runNetsh(args []string) error {
	out, err := exec.Command("netsh", args...).CombinedOutput()
	if err != nil {
		return fmt.Errorf("netsh: %v: %s", err, out)
	}
	return nil
}
