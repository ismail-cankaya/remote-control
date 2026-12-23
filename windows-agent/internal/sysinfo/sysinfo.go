// Package sysinfo, system.info yanıtı için PC'nin anlık durumunu toplar.
package sysinfo

import (
	"context"
	"net"
	"os"
	"runtime"
	"sort"
	"sync"
	"time"

	"github.com/shirou/gopsutil/v4/cpu"
	"github.com/shirou/gopsutil/v4/disk"
	"github.com/shirou/gopsutil/v4/host"
	"github.com/shirou/gopsutil/v4/mem"
	gnet "github.com/shirou/gopsutil/v4/net"
)

// Info, protocol/README.md §5.5 biçimindeki system.info sonucudur.
type Info struct {
	Hostname      string   `json:"hostname"`
	OSVersion     string   `json:"osVersion"`
	UptimeSeconds uint64   `json:"uptimeSeconds"`
	CPU           CPU      `json:"cpu"`
	Memory        Memory   `json:"memory"`
	Disks         []Disk   `json:"disks"`
	Network       []Net    `json:"network"`
	Battery       *Battery `json:"battery"`
	ActiveWindow  *string  `json:"activeWindow"`
	// Model, cihaz modelidir; Windows ajanı bilmez ve null gönderir (§5.5).
	Model *string `json:"model"`
}

type CPU struct {
	Model   string  `json:"model"`
	Cores   int     `json:"cores"`
	Percent float64 `json:"percent"`
}

type Memory struct {
	TotalBytes uint64 `json:"totalBytes"`
	UsedBytes  uint64 `json:"usedBytes"`
}

type Disk struct {
	Mount      string `json:"mount"`
	Label      string `json:"label"`
	TotalBytes uint64 `json:"totalBytes"`
	FreeBytes  uint64 `json:"freeBytes"`
}

type Net struct {
	Name          string   `json:"name"`
	IPv4          []string `json:"ipv4"`
	RxBytesPerSec uint64   `json:"rxBytesPerSec"`
	TxBytesPerSec uint64   `json:"txBytesPerSec"`
}

type Battery struct {
	Percent  int  `json:"percent"`
	Charging bool `json:"charging"`
	// OnAC prizde mi; dolum sınırındaki pil prizdeyken de dolmuyor görünür.
	OnAC bool `json:"-"`
}

type ioCounter struct{ rx, tx uint64 }

type iface struct {
	name string
	ipv4 []string
}

type cpuSample struct {
	busy, total float64
	at          time.Time
}

// cpuSampleMaxAge'den eski bir önceki örnek varsa CPU yüzdesi için kısa bir
// ikinci örnek alınır.
const (
	cpuSampleMaxAge = 10 * time.Second
	cpuSampleGap    = 250 * time.Millisecond
)

// Collector, ardışık çağrılar arasındaki farktan CPU ve ağ hızını hesaplar.
type Collector struct {
	osVersion string

	now         func() time.Time
	netCounters func() (map[string]ioCounter, error)
	interfaces  func() ([]iface, error)

	mu       sync.Mutex
	model    string
	prevCPU  *cpuSample
	prevNet  map[string]ioCounter
	prevNetT time.Time
}

func NewCollector(osVersion string) *Collector {
	return &Collector{
		osVersion:   osVersion,
		now:         time.Now,
		netCounters: realNetCounters,
		interfaces:  realInterfaces,
	}
}

// Collect anlık durumu döndürür. Tek tek alınamayan alanlar boş/sıfır kalır;
// yalnız bellek okunamazsa hata döner.
func (c *Collector) Collect(ctx context.Context) (Info, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	vm, err := mem.VirtualMemoryWithContext(ctx)
	if err != nil {
		return Info{}, err
	}
	info := Info{
		OSVersion: c.osVersion,
		Memory:    Memory{TotalBytes: vm.Total, UsedBytes: vm.Used},
		CPU:       CPU{Model: c.cpuModel(ctx), Cores: runtime.NumCPU(), Percent: c.cpuPercent(ctx)},
		Disks:     disks(ctx),
		Network:   c.network(),
		Battery:   battery(),
	}
	info.Hostname, _ = os.Hostname()
	info.UptimeSeconds, _ = host.UptimeWithContext(ctx)
	return info, nil
}

func (c *Collector) cpuModel(ctx context.Context) string {
	if c.model == "" {
		if infos, err := cpu.InfoWithContext(ctx); err == nil && len(infos) > 0 {
			c.model = infos[0].ModelName
		}
	}
	return c.model
}

func sampleCPU(ctx context.Context, now time.Time) *cpuSample {
	ts, err := cpu.TimesWithContext(ctx, false)
	if err != nil || len(ts) == 0 {
		return nil
	}
	t := ts[0]
	total := t.User + t.System + t.Idle + t.Nice + t.Iowait + t.Irq + t.Softirq + t.Steal
	return &cpuSample{busy: total - t.Idle, total: total, at: now}
}

func (c *Collector) cpuPercent(ctx context.Context) float64 {
	if c.prevCPU == nil || c.now().Sub(c.prevCPU.at) > cpuSampleMaxAge {
		c.prevCPU = sampleCPU(ctx, c.now())
		select {
		case <-time.After(cpuSampleGap):
		case <-ctx.Done():
			return 0
		}
	}
	cur := sampleCPU(ctx, c.now())
	prev := c.prevCPU
	c.prevCPU = cur
	if cur == nil || prev == nil || cur.total <= prev.total {
		return 0
	}
	p := (cur.busy - prev.busy) / (cur.total - prev.total) * 100
	return clamp(p)
}

func clamp(p float64) float64 {
	if p < 0 {
		return 0
	}
	if p > 100 {
		return 100
	}
	return p
}

func disks(ctx context.Context) []Disk {
	out := []Disk{}
	parts, err := disk.PartitionsWithContext(ctx, false)
	if err != nil {
		return out
	}
	for _, p := range parts {
		u, err := disk.UsageWithContext(ctx, p.Mountpoint+`\`)
		if err != nil || u.Total == 0 {
			continue // ortamsız sürücü vb.
		}
		out = append(out, Disk{Mount: p.Mountpoint, Label: volumeLabel(p.Mountpoint), TotalBytes: u.Total, FreeBytes: u.Free})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Mount < out[j].Mount })
	return out
}

// network, IPv4 adresi olan etkin bağdaştırıcıları ve önceki çağrıdan bu yana
// hızlarını döndürür.
func (c *Collector) network() []Net {
	out := []Net{}
	ifs, err := c.interfaces()
	if err != nil {
		return out
	}
	counters, _ := c.netCounters()
	now := c.now()
	elapsed := now.Sub(c.prevNetT).Seconds()
	for _, i := range ifs {
		n := Net{Name: i.name, IPv4: i.ipv4}
		cur, ok := counters[i.name]
		prev, had := c.prevNet[i.name]
		if ok && had && elapsed > 0 {
			n.RxBytesPerSec = rate(prev.rx, cur.rx, elapsed)
			n.TxBytesPerSec = rate(prev.tx, cur.tx, elapsed)
		}
		out = append(out, n)
	}
	c.prevNet, c.prevNetT = counters, now
	return out
}

func rate(prev, cur uint64, secs float64) uint64 {
	if cur < prev {
		return 0
	}
	return uint64(float64(cur-prev) / secs)
}

func realNetCounters() (map[string]ioCounter, error) {
	stats, err := gnet.IOCounters(true)
	if err != nil {
		return nil, err
	}
	m := make(map[string]ioCounter, len(stats))
	for _, s := range stats {
		m[s.Name] = ioCounter{rx: s.BytesRecv, tx: s.BytesSent}
	}
	return m, nil
}

func realInterfaces() ([]iface, error) {
	ifs, err := net.Interfaces()
	if err != nil {
		return nil, err
	}
	var out []iface
	for _, i := range ifs {
		if i.Flags&net.FlagUp == 0 || i.Flags&net.FlagLoopback != 0 {
			continue
		}
		addrs, err := i.Addrs()
		if err != nil {
			continue
		}
		var v4 []string
		for _, a := range addrs {
			if ipn, ok := a.(*net.IPNet); ok {
				if ip := ipn.IP.To4(); ip != nil && !ip.IsLinkLocalUnicast() {
					v4 = append(v4, ip.String())
				}
			}
		}
		if len(v4) > 0 {
			out = append(out, iface{name: i.Name, ipv4: v4})
		}
	}
	return out, nil
}
