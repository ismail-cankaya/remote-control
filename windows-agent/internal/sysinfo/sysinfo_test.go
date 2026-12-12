package sysinfo

import (
	"context"
	"strings"
	"testing"
	"time"
)

func TestCollectSaneValues(t *testing.T) {
	c := NewCollector("Windows test (1)")
	info, err := c.Collect(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if info.Hostname == "" || info.OSVersion != "Windows test (1)" {
		t.Errorf("hostname=%q os=%q", info.Hostname, info.OSVersion)
	}
	if info.UptimeSeconds == 0 {
		t.Error("uptime 0")
	}
	if info.CPU.Cores <= 0 || info.CPU.Percent < 0 || info.CPU.Percent > 100 {
		t.Errorf("cpu = %+v", info.CPU)
	}
	if info.CPU.Model == "" {
		t.Error("cpu model boş")
	}
	if info.Memory.TotalBytes == 0 || info.Memory.UsedBytes == 0 || info.Memory.UsedBytes > info.Memory.TotalBytes {
		t.Errorf("memory = %+v", info.Memory)
	}
	var hasC bool
	for _, d := range info.Disks {
		if strings.EqualFold(d.Mount, "C:") {
			hasC = d.TotalBytes > 0 && d.FreeBytes <= d.TotalBytes
		}
	}
	if !hasC {
		t.Errorf("C: diski yok veya hatalı: %+v", info.Disks)
	}
	if info.Disks == nil || info.Network == nil {
		t.Error("disks/network JSON'da null olmamalı")
	}
	if info.ActiveWindow != nil {
		t.Error("activeWindow bu katmanda nil olmalı")
	}
}

func TestNetworkRatesFromSecondSample(t *testing.T) {
	c := NewCollector("x")
	now := time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)
	rx, tx := uint64(10_000), uint64(5_000)
	c.now = func() time.Time { return now }
	c.netCounters = func() (map[string]ioCounter, error) {
		return map[string]ioCounter{"Wi-Fi": {rx: rx, tx: tx}}, nil
	}
	c.interfaces = func() ([]iface, error) {
		return []iface{{name: "Wi-Fi", ipv4: []string{"192.168.1.20"}}}, nil
	}
	first := c.network()
	if len(first) != 1 || first[0].RxBytesPerSec != 0 || first[0].TxBytesPerSec != 0 {
		t.Fatalf("ilk örnek = %+v", first)
	}
	now = now.Add(2 * time.Second)
	rx += 4000
	tx += 1000
	second := c.network()
	if second[0].RxBytesPerSec != 2000 || second[0].TxBytesPerSec != 500 {
		t.Errorf("ikinci örnek = %+v", second[0])
	}
	if second[0].Name != "Wi-Fi" || second[0].IPv4[0] != "192.168.1.20" {
		t.Errorf("ad/ip = %+v", second[0])
	}
	// Sayaç sıfırlanırsa (bağdaştırıcı yeniden başladı) negatif hız yok.
	now = now.Add(time.Second)
	rx = 10
	if third := c.network(); third[0].RxBytesPerSec != 0 {
		t.Errorf("sıfırlanan sayaç = %+v", third[0])
	}
}
