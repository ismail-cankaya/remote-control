//go:build windows

package ipc

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"sync"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/protocol"
)

// CallTimeout, servisten yardımcıya bir çağrının varsayılan zaman aşımıdır.
const CallTimeout = 5 * time.Second

var (
	ErrPeerMismatch = errors.New("ipc: beklenmeyen istemci süreci")
	ErrClosed       = errors.New("ipc: bağlantı kapandı")
	ErrTimeout      = errors.New("ipc: yardımcı zamanında yanıt vermedi")
)

// Listener tek örnekli bir boru sunucusudur.
type Listener struct {
	name string
	mu   sync.Mutex
	h    windows.Handle
}

// Listen boruyu oluşturur (FILE_FLAG_FIRST_PIPE_INSTANCE, tek örnek; DACL:
// SYSTEM ve user). Aynı adla boru varsa hata döner.
func Listen(name string, user *windows.SID) (*Listener, error) {
	return listen(name, pipeSDDL(user))
}

// ListenSystemOnly, yalnız SYSTEM'in bağlanabildiği boruyu oluşturur (ekran yardımcısı).
func ListenSystemOnly(name string) (*Listener, error) { return listen(name, systemOnlySDDL) }

func listen(name, sddl string) (*Listener, error) {
	h, err := createPipe(name, sddl)
	if err != nil {
		return nil, err
	}
	return &Listener{name: name, h: h}, nil
}

// Name boru adıdır.
func (l *Listener) Name() string { return l.name }

// Accept bir istemci bekler. İstemci süreci expectPID değilse bağlantıyı
// keser ve ErrPeerMismatch döndürür. Başarılı olursa boru Conn'a geçer.
func (l *Listener) Accept(ctx context.Context, expectPID uint32) (*Conn, error) {
	h, err := l.acceptHandle(ctx, expectPID)
	if err != nil {
		return nil, err
	}
	c := &Conn{
		f:       os.NewFile(uintptr(h), l.name),
		PID:     expectPID,
		pending: map[int64]chan protocol.Message{},
		done:    make(chan struct{}),
	}
	go c.readLoop()
	return c, nil
}

// acceptHandle istemciyi bekler, PID'ini doğrular ve boru tutamacını devreder.
func (l *Listener) acceptHandle(ctx context.Context, expectPID uint32) (windows.Handle, error) {
	l.mu.Lock()
	h := l.h
	l.mu.Unlock()
	if h == windows.InvalidHandle {
		return windows.InvalidHandle, ErrClosed
	}
	if err := connectPipe(ctx, h); err != nil {
		return windows.InvalidHandle, err
	}
	var pid uint32
	if err := windows.GetNamedPipeClientProcessId(h, &pid); err != nil || pid != expectPID {
		windows.DisconnectNamedPipe(h)
		return windows.InvalidHandle, fmt.Errorf("%w (pid %d, beklenen %d)", ErrPeerMismatch, pid, expectPID)
	}
	l.mu.Lock()
	l.h = windows.InvalidHandle
	l.mu.Unlock()
	return h, nil
}

// Close, Accept'e geçmemiş boruyu kapatır.
func (l *Listener) Close() error {
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.h == windows.InvalidHandle {
		return nil
	}
	err := windows.CloseHandle(l.h)
	l.h = windows.InvalidHandle
	return err
}

// Conn, servis tarafındaki bağlantıdır: istek gönderir, yanıt bekler.
type Conn struct {
	f   *os.File
	PID uint32
	// Timeout, Call zaman aşımıdır (0 → CallTimeout).
	Timeout time.Duration

	wmu sync.Mutex

	mu      sync.Mutex
	nextID  int64
	pending map[int64]chan protocol.Message
	closed  bool

	done      chan struct{}
	closeOnce sync.Once
}

// Done bağlantı kapanınca kapanır.
func (c *Conn) Done() <-chan struct{} { return c.done }

// Close bağlantıyı kapatır; bekleyen çağrılar ErrClosed alır.
func (c *Conn) Close() error {
	c.closeOnce.Do(func() {
		c.mu.Lock()
		c.closed = true
		c.mu.Unlock()
		close(c.done)
		c.f.Close()
	})
	return nil
}

// Call yardımcıya istek gönderir. Yardımcının hata yanıtı *protocol.Error
// olarak döner.
func (c *Conn) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	raw := json.RawMessage("{}")
	if params != nil {
		b, err := json.Marshal(params)
		if err != nil {
			return nil, err
		}
		raw = b
	}
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		return nil, ErrClosed
	}
	c.nextID++
	id := c.nextID
	ch := make(chan protocol.Message, 1)
	c.pending[id] = ch
	c.mu.Unlock()
	defer func() {
		c.mu.Lock()
		delete(c.pending, id)
		c.mu.Unlock()
	}()

	b, err := protocol.Encode(protocol.Message{Kind: protocol.KindRequest, ID: id, Method: method, Params: raw})
	if err != nil {
		return nil, err
	}
	c.wmu.Lock()
	err = writeFrame(c.f, b)
	c.wmu.Unlock()
	if errors.Is(err, ErrFrameTooLarge) {
		return nil, err // hiçbir şey yazılmadı; bağlantı sağlam
	}
	if err != nil {
		c.Close()
		return nil, ErrClosed
	}

	timeout := c.Timeout
	if timeout <= 0 {
		timeout = CallTimeout
	}
	if dl, ok := ctx.Deadline(); ok {
		timeout = time.Until(dl) // ctx son tarihi (ör. screen.confirm 60 sn) Timeout'un yerine geçer
	}
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	select {
	case m := <-ch:
		return result(m)
	case <-c.done:
		select {
		case m := <-ch:
			return result(m)
		default:
			return nil, ErrClosed
		}
	case <-timer.C:
		return nil, ErrTimeout
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

// Notify yardımcıya bildirim gönderir: olay zarfı (`id`'siz), yanıt beklenmez. Yardımcı
// bildirimleri geliş sırasıyla işler.
func (c *Conn) Notify(method string, params any) error {
	raw := json.RawMessage("{}")
	if params != nil {
		b, err := json.Marshal(params)
		if err != nil {
			return err
		}
		raw = b
	}
	c.mu.Lock()
	closed := c.closed
	c.mu.Unlock()
	if closed {
		return ErrClosed
	}
	b, err := protocol.Encode(protocol.Message{Kind: protocol.KindEvent, Event: method, Data: raw})
	if err != nil {
		return err
	}
	c.wmu.Lock()
	err = writeFrame(c.f, b)
	c.wmu.Unlock()
	if errors.Is(err, ErrFrameTooLarge) {
		return err
	}
	if err != nil {
		c.Close()
		return ErrClosed
	}
	return nil
}

func result(m protocol.Message) (json.RawMessage, error) {
	if m.Kind == protocol.KindError {
		return nil, m.Error
	}
	return m.Result, nil
}

func (c *Conn) readLoop() {
	defer c.Close()
	for {
		b, err := readFrame(c.f)
		if err != nil {
			return
		}
		m, err := protocol.Decode(b)
		if err != nil {
			return // bozuk yardımcı: bağlantı kesilir
		}
		if m.Kind != protocol.KindResponse && m.Kind != protocol.KindError {
			continue // yardımcıdan gelen istek/olay yok sayılır
		}
		c.mu.Lock()
		ch := c.pending[m.ID]
		c.mu.Unlock()
		if ch != nil {
			select {
			case ch <- m:
			default:
			}
		}
	}
}
