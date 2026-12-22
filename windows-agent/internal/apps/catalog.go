package apps

import (
	"context"
	"errors"
	"log/slog"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

const (
	// maxAge'den eski liste bir sonraki istekte arka planda yenilenir.
	maxAge = 5 * time.Minute
	// scanTimeout, takılan bir kaynağın taramayı bitirmesini beklemenin sınırıdır.
	scanTimeout = 30 * time.Second
)

var errSourceBusy = errors.New("önceki tarama hâlâ sürüyor")

// NamedSource, günlükte adı geçen kaynaktır.
type NamedSource struct {
	Name string
	Source
	busy chan struct{}
}

// Named kaynağı adlandırır.
func Named(name string, s Source) *NamedSource {
	return &NamedSource{Name: name, Source: s, busy: make(chan struct{}, 1)}
}

// list kaynağı kendi goroutine'inde çalıştırır. Takılan kaynak beklenmez ve bitene kadar
// yeniden başlatılmaz.
func (n *NamedSource) list(ctx context.Context) ([]App, error) {
	select {
	case n.busy <- struct{}{}:
	default:
		return nil, errSourceBusy
	}
	type result struct {
		apps []App
		err  error
	}
	ch := make(chan result, 1)
	go func() {
		defer func() { <-n.busy }()
		a, err := n.List(ctx)
		ch <- result{a, err}
	}()
	select {
	case r := <-ch:
		return r.apps, r.err
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

// Catalog, son taranan listeyi bellekte tutar. Tarama arka planda ve aynı anda en çok bir
// kez yapılır; çağıranlar beklemez.
type Catalog struct {
	sources []*NamedSource
	log     *slog.Logger
	now     func() time.Time

	mu       sync.Mutex
	last     [][]App // kaynak başına son sağlam liste
	apps     []App
	scanned  time.Time // sıfır: henüz hiç taranmadı
	scanning bool
}

func NewCatalog(log *slog.Logger, sources ...*NamedSource) *Catalog {
	return &Catalog{sources: sources, log: log, now: time.Now, last: make([][]App, len(sources))}
}

// List güncel listeyi döner; ready false ise tarama sürüyordur. Dönen dilim değiştirilmez.
func (c *Catalog) List(refresh bool) (list []App, ready bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if !c.scanning && (refresh || c.scanned.IsZero() || c.now().Sub(c.scanned) > maxAge) {
		c.scanning = true
		go c.scan()
	}
	return c.apps, !c.scanning
}

func (c *Catalog) scan() {
	start := time.Now()
	ctx, cancel := context.WithTimeout(context.Background(), scanTimeout)
	defer cancel()
	lists := make([][]App, len(c.sources))
	failed := make([]bool, len(c.sources))
	var wg sync.WaitGroup
	for i, s := range c.sources {
		wg.Go(func() {
			l, err := s.list(ctx)
			if err != nil {
				c.log.Warn("uygulama kaynağı okunamadı", "source", s.Name, "err", err)
				failed[i] = true
				return
			}
			lists[i] = l
		})
	}
	wg.Wait()
	// Okunamayan kaynağın son sağlam listesi kalır. last'a yalnız tarama dokunur (tek tarama).
	for i := range lists {
		if failed[i] {
			lists[i] = c.last[i]
		}
	}
	c.last = lists
	merged := Merge(lists...)
	c.log.Info("uygulamalar tarandı", "count", len(merged), "ms", time.Since(start).Milliseconds())
	c.mu.Lock()
	defer c.mu.Unlock()
	c.apps, c.scanned, c.scanning = merged, c.now(), false
}

// Get kimliği listede arar.
func (c *Catalog) Get(id string) (App, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	for _, a := range c.apps {
		if a.ID == id {
			return a, true
		}
	}
	return App{}, false
}

// Scanned: en az bir tarama bitti mi?
func (c *Catalog) Scanned() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return !c.scanned.IsZero()
}

// ForWindow, pencerenin ait olduğu uygulamayı bulur: önce uygulama kimliği (AUMID), sonra
// oyunun klasörü, sonra tek bir uygulamaya giden .exe yolu.
func (c *Catalog) ForWindow(aumid, exe string) (App, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if aumid != "" {
		for _, a := range c.apps {
			if a.Source == SourceStart && strings.EqualFold(a.ID, SourceStart+":"+aumid) {
				return a, true
			}
		}
	}
	if exe == "" {
		return App{}, false
	}
	key := pathKey(exe)
	var found App
	n := 0
	for _, a := range c.apps {
		if a.Dir != "" && strings.HasPrefix(key, pathKey(a.Dir)+string(filepath.Separator)) {
			return a, true
		}
		if a.Target != "" && pathKey(a.Target) == key {
			found = a
			n++
		}
	}
	return found, n == 1
}
