package digitalbalance

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"sync"
	"time"
)

// link tek bağlantıdır: satır başına bir JSON zarfı. Motor da istek yollar (balance.verify).
type link struct {
	rwc     io.ReadWriteCloser
	version int
	verify  func(key, password string) *Error
	host    *Host // motorun bildiği son durum; Bridge.hostMu altında
	done    chan struct{}
	wake    chan struct{} // sırada olay var
	once    sync.Once

	wmu sync.Mutex

	mu     sync.Mutex
	next   int64
	wait   map[int64]chan message
	events []message
	err    error
}

func newLink(rwc io.ReadWriteCloser, verify func(key, password string) *Error) *link {
	c := &link{rwc: rwc, version: Version, verify: verify, done: make(chan struct{}), wake: make(chan struct{}, 1), wait: map[int64]chan message{}}
	go c.read()
	return c
}

func (c *link) close() { c.once.Do(func() { c.rwc.Close() }) }

func (c *link) read() {
	sc := bufio.NewScanner(c.rwc)
	sc.Buffer(make([]byte, 0, 4096), maxMessage)
	for sc.Scan() {
		var m message
		if err := json.Unmarshal(sc.Bytes(), &m); err != nil {
			continue
		}
		switch {
		case m.Method != "":
			go c.answer(m)
		case m.Event != "": // okuma beklemesin: olayı işleyen motora soru sorar
			c.mu.Lock()
			c.events = append(c.events, m)
			c.mu.Unlock()
			select {
			case c.wake <- struct{}{}:
			default:
			}
		default:
			c.mu.Lock()
			w := c.wait[m.ID]
			delete(c.wait, m.ID)
			c.mu.Unlock()
			if w != nil {
				w <- m
			}
		}
	}
	c.mu.Lock()
	if c.err = sc.Err(); c.err == nil {
		c.err = io.EOF
	}
	c.mu.Unlock()
	c.close()
	close(c.done)
}

// take biriken olayları sırasıyla verir.
func (c *link) take() []message {
	c.mu.Lock()
	defer c.mu.Unlock()
	out := c.events
	c.events = nil
	return out
}

func (c *link) answer(m message) {
	out := message{V: c.version, ID: m.ID}
	var p struct {
		Key      string `json:"key"`
		Password string `json:"password"`
	}
	switch {
	case m.Method != methodVerify:
		out.Error = &Error{Code: "unknown_method", Message: "bilinmeyen metot"}
	case json.Unmarshal(m.Params, &p) != nil:
		out.Error = &Error{Code: "invalid_params", Message: "params çözülemedi"}
	default:
		if out.Error = c.verify(p.Key, p.Password); out.Error == nil {
			out.Result = json.RawMessage("{}")
		}
	}
	_ = c.send(out)
}

func (c *link) send(m message) error {
	b, err := json.Marshal(m)
	if err != nil {
		return err
	}
	if len(b) >= maxMessage {
		return &Error{Code: "invalid_params", Message: "istek çok büyük"}
	}
	c.wmu.Lock()
	defer c.wmu.Unlock()
	if _, err = c.rwc.Write(append(b, '\n')); err != nil {
		return errors.Join(ErrNoEngine, err)
	}
	return nil
}

func (c *link) call(ctx context.Context, limit time.Duration, method string, from *From, params any) (json.RawMessage, error) {
	ctx, cancel := context.WithTimeout(ctx, limit)
	defer cancel()
	raw, given := params.(json.RawMessage)
	if !given && params != nil {
		var err error
		if raw, err = json.Marshal(params); err != nil {
			return nil, err
		}
	}
	w := make(chan message, 1)
	c.mu.Lock()
	c.next++
	id := c.next
	c.wait[id] = w
	c.mu.Unlock()
	defer func() {
		c.mu.Lock()
		delete(c.wait, id)
		c.mu.Unlock()
	}()
	if err := c.send(message{V: c.version, ID: id, Method: method, From: from, Params: raw}); err != nil {
		return nil, err
	}
	select {
	case m := <-w:
		if m.Error != nil {
			return nil, m.Error
		}
		return m.Result, nil
	case <-c.done:
		return nil, ErrNoEngine
	case <-ctx.Done():
		return nil, errors.Join(ErrNoEngine, ctx.Err())
	}
}
