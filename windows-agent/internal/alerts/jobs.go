package alerts

import (
	"context"
	"errors"
	"slices"

	"remotecontrol/windows-agent/internal/process"
)

// KindJob, izlenen işlemin bittiğidir; yalnız izlemeyi isteyen kumandaya gider.
const KindJob = "job"

// maxJobs, kumanda başına izlenebilecek işlem sayısıdır.
const maxJobs = 20

// ErrTooMany, kumandanın izleme sınırı dolmuştur.
var ErrTooMany = errors.New("çok fazla izlenen işlem")

type jobKey struct {
	client string
	pid    uint32
}

// Watch işlemin bitişini izler. Zaten izleniyorsa bir şey yapmaz. İzleme bellektedir: ajan
// yeniden başlarsa düşer.
func (h *Hub) Watch(client string, pid uint32, name string) error {
	k := jobKey{client, pid}
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.jobs[k] != nil {
		return nil
	}
	n := 0
	for j := range h.jobs {
		if j.client == client {
			n++
		}
	}
	if n >= maxJobs {
		return ErrTooMany
	}
	ctx, cancel := context.WithCancel(context.Background())
	name, done, err := h.o.WaitExit(ctx, pid, name)
	if err != nil {
		cancel()
		return err
	}
	me := &waiter{cancel}
	h.jobs[k] = me
	go func() {
		e := <-done
		cancel()
		h.mu.Lock()
		defer h.mu.Unlock()
		if h.jobs[k] != me {
			return // izleme kaldırılmış
		}
		delete(h.jobs, k)
		if e.OK {
			h.add(Alert{Kind: KindJob, Name: name, ExitCode: e.Code, client: client})
		}
	}()
	return nil
}

// Unwatch izlemeyi bırakır.
func (h *Hub) Unwatch(client string, pid uint32) {
	h.mu.Lock()
	defer h.mu.Unlock()
	k := jobKey{client, pid}
	if j := h.jobs[k]; j != nil {
		j.cancel()
		delete(h.jobs, k)
	}
}

// Watched, kumandanın izlediği işlemlerdir.
func (h *Hub) Watched(client string) []uint32 {
	h.mu.Lock()
	defer h.mu.Unlock()
	out := []uint32{}
	for k := range h.jobs {
		if k.client == client {
			out = append(out, k.pid)
		}
	}
	slices.Sort(out)
	return out
}

// WaitFunc [process.WaitExit] biçimidir.
type WaitFunc func(ctx context.Context, pid uint32, name string) (string, <-chan process.Exit, error)
