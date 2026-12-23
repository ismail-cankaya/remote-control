package bluetooth

import (
	"context"
	"errors"
	"log/slog"
	"net"
	"sync"
	"time"
)

const (
	// MaxConns, aynı anda açık Bluetooth bağlantısı sınırıdır (ADR-0042 §9).
	MaxConns = 3
	// checkEvery, radyonun ve ayarın yoklanma aralığıdır.
	checkEvery = 15 * time.Second
	// sleepGap: iki yoklama arası bundan uzunsa bilgisayar uyumuştur.
	sleepGap = 4 * checkEvery
)

// Options, Hub'ın işletim sistemine bağlandığı yerlerdir.
type Options struct {
	// Listen, yeni bir dinleyici açar; radyo yoksa hata döner.
	Listen func() (net.Listener, error)
	// Radio, radyonun şu an açık olup olmadığıdır.
	Radio func() bool
	// Allowed, kullanıcının ayarıdır.
	Allowed func() bool
	Log     *slog.Logger
	Now     func() time.Time
}

// Hub, hiç kapanmayan bir net.Listener'dır: radyo ya da ayar kapanınca alttaki dinleyiciyi
// kapatır, geri gelince ve uykudan sonra yenisini açar. Ajan Bluetooth'suz da çalışır.
type Hub struct {
	o     Options
	conns chan net.Conn
	done  chan struct{}
	once  sync.Once
	kick  chan struct{}

	mu     sync.Mutex
	ln     net.Listener
	open   map[*hubConn]struct{}
	warned bool
}

// NewHub, Run çağrılana dek dinlemez.
func NewHub(o Options) *Hub {
	if o.Now == nil {
		o.Now = time.Now
	}
	return &Hub{o: o, conns: make(chan net.Conn), done: make(chan struct{}), kick: make(chan struct{}, 1), open: map[*hubConn]struct{}{}}
}

// Run, ctx bitene ya da Close çağrılana dek dinleyiciyi ayakta tutar.
func (h *Hub) Run(ctx context.Context) {
	defer h.Close()
	t := time.NewTicker(checkEvery)
	defer t.Stop()
	last := h.o.Now().Round(0) // duvar saati: tekdüze saat uykuda durabilir
	for {
		now := h.o.Now().Round(0)
		h.check(now.Sub(last) > sleepGap)
		last = now
		select {
		case <-ctx.Done():
			return
		case <-h.done:
			return
		case <-h.kick:
		case <-t.C:
		}
	}
}

// Changed, ayar değişince hemen baktırır.
func (h *Hub) Changed() {
	select {
	case h.kick <- struct{}{}:
	default:
	}
}

func (h *Hub) check(slept bool) {
	allowed := h.o.Allowed()
	if !allowed {
		h.stop()
		h.dropAll()
		return
	}
	if slept || !h.o.Radio() {
		h.stop()
	}
	h.mu.Lock()
	running := h.ln != nil
	h.mu.Unlock()
	if running || !h.o.Radio() {
		return
	}
	ln, err := h.o.Listen()
	h.mu.Lock()
	defer h.mu.Unlock()
	if err != nil {
		if !h.warned { // her yoklamada yinelenmesin
			h.o.Log.Warn("Bluetooth dinlenemiyor; radyo gelince yeniden denenir", "err", err)
		}
		h.warned = true
		return
	}
	select {
	case <-h.done:
		_ = ln.Close()
		return
	default:
	}
	h.warned = false
	h.ln = ln
	h.o.Log.Info("Bluetooth dinleniyor", "addr", ln.Addr().String())
	go h.accept(ln)
}

func (h *Hub) accept(ln net.Listener) {
	for {
		c, err := ln.Accept()
		if err != nil {
			h.mu.Lock()
			if h.ln == ln {
				h.ln = nil // sonraki yoklamada yenisi açılır
			}
			h.mu.Unlock()
			_ = ln.Close()
			return
		}
		hc := &hubConn{Conn: c, h: h}
		h.mu.Lock()
		full := len(h.open) >= MaxConns || h.ln != ln
		if !full {
			h.open[hc] = struct{}{}
		}
		h.mu.Unlock()
		if full {
			_ = c.Close()
			continue
		}
		select {
		case h.conns <- hc:
		case <-h.done:
			_ = hc.Close()
			return
		}
	}
}

func (h *Hub) stop() {
	h.mu.Lock()
	ln := h.ln
	h.ln = nil
	h.mu.Unlock()
	if ln != nil {
		_ = ln.Close()
	}
}

func (h *Hub) dropAll() {
	h.mu.Lock()
	all := make([]*hubConn, 0, len(h.open))
	for c := range h.open {
		all = append(all, c)
	}
	h.mu.Unlock()
	for _, c := range all {
		_ = c.Close()
	}
}

// LocalAddress, bilgisayarın Bluetooth adresidir; dinlenmiyorsa boştur.
func (h *Hub) LocalAddress() string {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.ln == nil {
		return ""
	}
	return h.ln.Addr().String()
}

// Accept, net.Listener içindir.
func (h *Hub) Accept() (net.Conn, error) {
	select {
	case c := <-h.conns:
		return c, nil
	case <-h.done:
		return nil, net.ErrClosed
	}
}

// Close dinleyiciyi ve açık bağlantıları kapatır.
func (h *Hub) Close() error {
	h.once.Do(func() { close(h.done) })
	h.stop()
	h.dropAll()
	return nil
}

// Addr, net.Listener içindir.
func (h *Hub) Addr() net.Addr { return Addr(0) }

type hubConn struct {
	net.Conn
	h    *Hub
	once sync.Once
}

func (c *hubConn) Close() error {
	err := net.ErrClosed
	c.once.Do(func() {
		c.h.mu.Lock()
		delete(c.h.open, c)
		c.h.mu.Unlock()
		err = c.Conn.Close()
	})
	if errors.Is(err, net.ErrClosed) {
		return nil
	}
	return err
}
