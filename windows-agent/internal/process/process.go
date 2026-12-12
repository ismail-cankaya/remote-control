//go:build windows

// Package process, PC'deki işlemleri listeler ve sonlandırır (process.*).
package process

import (
	"context"
	"errors"
	"fmt"
	"os"
	"runtime"
	"strings"
	"sync"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	ErrProtected    = errors.New("process: korunan işlem")
	ErrNotFound     = errors.New("process: işlem bulunamadı")
	ErrAccessDenied = errors.New("process: erişim reddedildi")
	// ErrChanged: PID artık beklenen ada sahip işleme ait değil (PID yeniden kullanıldı).
	ErrChanged = errors.New("process: işlem değişti")
)

// Info, process.list öğesidir.
type Info struct {
	PID         uint32  `json:"pid"`
	Name        string  `json:"name"`
	CPUPercent  float64 `json:"cpuPercent"`
	MemoryBytes uint64  `json:"memoryBytes"`
	SessionID   uint32  `json:"sessionId"`
}

var (
	modKernel32                 = windows.NewLazySystemDLL("kernel32.dll")
	procK32GetProcessMemoryInfo = modKernel32.NewProc("K32GetProcessMemoryInfo")
	procIsProcessCritical       = modKernel32.NewProc("IsProcessCritical")
)

type processMemoryCounters struct {
	cb                         uint32
	PageFaultCount             uint32
	PeakWorkingSetSize         uintptr
	WorkingSetSize             uintptr
	QuotaPeakPagedPoolUsage    uintptr
	QuotaPagedPoolUsage        uintptr
	QuotaPeakNonPagedPoolUsage uintptr
	QuotaNonPagedPoolUsage     uintptr
	PagefileUsage              uintptr
	PeakPagefileUsage          uintptr
}

// agentBinaries, ajanın kendi süreçleridir; sonlandırılmaz.
var agentBinaries = []string{"rc-service.exe", "rc-session.exe", "rc-testagent.exe"}

func isAgentBinary(name string) bool {
	for _, b := range agentBinaries {
		if strings.EqualFold(name, b) {
			return true
		}
	}
	return false
}

const (
	cpuSampleMaxAge = 10 * time.Second
	cpuSampleGap    = 250 * time.Millisecond
)

type cpuKey struct {
	pid     uint32
	created int64
}

type entry struct {
	pid  uint32
	name string
}

// Manager işlemleri listeler; CPU yüzdesi için önceki örneği saklar.
type Manager struct {
	protected map[uint32]bool
	terminate func(windows.Handle) error

	mu       sync.Mutex
	prevCPU  map[cpuKey]int64 // 100 ns biriminde kernel+user süresi
	prevTime time.Time
}

// NewManager oluşturur. protected'taki PID'ler, 0, 4 ve kendi PID'i
// sonlandırılamaz.
func NewManager(protected []uint32) *Manager {
	m := &Manager{
		protected: map[uint32]bool{0: true, 4: true, uint32(os.Getpid()): true},
		terminate: func(h windows.Handle) error { return windows.TerminateProcess(h, 1) },
	}
	for _, p := range protected {
		m.protected[p] = true
	}
	return m
}

func snapshot() ([]entry, error) {
	snap, err := windows.CreateToolhelp32Snapshot(windows.TH32CS_SNAPPROCESS, 0)
	if err != nil {
		return nil, fmt.Errorf("CreateToolhelp32Snapshot: %w", err)
	}
	defer windows.CloseHandle(snap)
	var pe windows.ProcessEntry32
	pe.Size = uint32(unsafe.Sizeof(pe))
	var out []entry
	for err = windows.Process32First(snap, &pe); err == nil; err = windows.Process32Next(snap, &pe) {
		out = append(out, entry{pid: pe.ProcessID, name: windows.UTF16ToString(pe.ExeFile[:])})
	}
	return out, nil
}

type sample struct {
	key    cpuKey
	cpu    int64
	mem    uint64
	sessID uint32
	ok     bool
}

func measure(pid uint32) sample {
	s := sample{key: cpuKey{pid: pid}}
	_ = windows.ProcessIdToSessionId(pid, &s.sessID)
	h, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return s
	}
	defer windows.CloseHandle(h)
	var created, exited, kernel, user windows.Filetime
	if windows.GetProcessTimes(h, &created, &exited, &kernel, &user) == nil {
		s.key.created = created.Nanoseconds()
		s.cpu = ft(kernel) + ft(user)
		s.ok = true
	}
	var pmc processMemoryCounters
	pmc.cb = uint32(unsafe.Sizeof(pmc))
	if r, _, _ := procK32GetProcessMemoryInfo.Call(uintptr(h), uintptr(unsafe.Pointer(&pmc)), uintptr(pmc.cb)); r != 0 {
		s.mem = uint64(pmc.WorkingSetSize)
	}
	return s
}

func ft(f windows.Filetime) int64 { return int64(f.HighDateTime)<<32 | int64(f.LowDateTime) }

func (m *Manager) sampleAll(list []entry) (map[uint32]sample, time.Time) {
	out := make(map[uint32]sample, len(list))
	for _, e := range list {
		out[e.pid] = measure(e.pid)
	}
	return out, time.Now()
}

// List tüm işlemleri döndürür. CPU yüzdesi önceki List çağrısına göre
// hesaplanır; önceki örnek yoksa veya eskiyse kısa bir ikinci örnek alınır.
func (m *Manager) List(ctx context.Context) ([]Info, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	list, err := snapshot()
	if err != nil {
		return nil, err
	}
	if m.prevCPU == nil || time.Since(m.prevTime) > cpuSampleMaxAge {
		first, t := m.sampleAll(list)
		m.store(first, t)
		select {
		case <-time.After(cpuSampleGap):
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	cur, now := m.sampleAll(list)
	wall := now.Sub(m.prevTime)
	cores := float64(runtime.NumCPU())
	out := make([]Info, 0, len(list))
	for _, e := range list {
		s := cur[e.pid]
		info := Info{PID: e.pid, Name: e.name, MemoryBytes: s.mem, SessionID: s.sessID}
		if prev, ok := m.prevCPU[s.key]; ok && s.ok && wall > 0 && s.cpu >= prev {
			// 100 ns birimi → süre; tüm çekirdeklere oranla.
			used := time.Duration(s.cpu-prev) * 100
			p := float64(used) / float64(wall) / cores * 100
			if p > 100 {
				p = 100
			}
			info.CPUPercent = p
		}
		out = append(out, info)
	}
	m.store(cur, now)
	return out, nil
}

func (m *Manager) store(samples map[uint32]sample, t time.Time) {
	m.prevCPU = make(map[cpuKey]int64, len(samples))
	for _, s := range samples {
		if s.ok {
			m.prevCPU[s.key] = s.cpu
		}
	}
	m.prevTime = t
}

func nameOf(pid uint32) string {
	list, err := snapshot()
	if err != nil {
		return ""
	}
	for _, e := range list {
		if e.pid == pid {
			return e.name
		}
	}
	return ""
}

// Kill işlemi sonlandırır. Korunan, kritik veya ajana ait işlemler için
// ErrProtected; bulunamayan için ErrNotFound; işletim sistemi reddederse
// ErrAccessDenied. expectName boş değilse ve PID'nin şu anki adı ondan farklıysa
// (büyük/küçük harf duyarsız) ErrChanged: kumandanın listesi eskimiş, PID başka
// bir işleme geçmiş olabilir. Ad, işlem tutamacı açıkken denetlenir.
func (m *Manager) Kill(pid uint32, expectName string) error {
	if m.protected[pid] {
		return ErrProtected
	}
	h, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION|windows.PROCESS_TERMINATE, false, pid)
	if err != nil {
		switch {
		case errors.Is(err, windows.ERROR_INVALID_PARAMETER):
			return ErrNotFound
		case errors.Is(err, windows.ERROR_ACCESS_DENIED):
			return ErrAccessDenied
		}
		return fmt.Errorf("OpenProcess: %w", err)
	}
	defer windows.CloseHandle(h)
	var code uint32
	if windows.GetExitCodeProcess(h, &code) == nil && code != 259 /* STILL_ACTIVE */ {
		return ErrNotFound
	}
	name := nameOf(pid)
	if expectName != "" && !strings.EqualFold(name, expectName) {
		return ErrChanged
	}
	if isAgentBinary(name) {
		return ErrProtected
	}
	var critical int32
	if r, _, e := procIsProcessCritical.Call(uintptr(h), uintptr(unsafe.Pointer(&critical))); r == 0 {
		// Kritiklik doğrulanamıyorsa sonlandırma denenmez.
		return fmt.Errorf("IsProcessCritical: %w", e)
	}
	if critical != 0 {
		return ErrProtected
	}
	if err := m.terminate(h); err != nil {
		if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
			return ErrAccessDenied
		}
		return fmt.Errorf("TerminateProcess: %w", err)
	}
	return nil
}
