//go:build windows

package ipc

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"sync"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/protocol"
)

// Handler, yardımcı tarafında servisten gelen isteği işler.
type Handler func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error)

// ClientConn, yardımcı tarafındaki bağlantıdır.
type ClientConn struct {
	f   *os.File
	wmu sync.Mutex
}

// ServerInfo, boru sunucusu hakkında çekirdeğin bildirdiği bilgidir.
type ServerInfo struct {
	PID       uint32
	SessionID uint32
}

// Dial boruya bağlanır ve checkServer ile sunucuyu doğrular (üretimde
// ServerInSession0). PID ve oturum borudan okunur; sunucu süreci açılmaz.
func Dial(name string, checkServer func(ServerInfo) error) (*ClientConn, error) {
	h, err := dialPipe(name)
	if err != nil {
		return nil, err
	}
	var info ServerInfo
	if err := windows.GetNamedPipeServerProcessId(h, &info.PID); err != nil {
		windows.CloseHandle(h)
		return nil, fmt.Errorf("ipc: sunucu süreci okunamadı: %w", err)
	}
	if info.SessionID, err = pipeServerSessionID(h); err != nil {
		windows.CloseHandle(h)
		return nil, fmt.Errorf("ipc: sunucu oturumu okunamadı: %w", err)
	}
	if checkServer != nil {
		if err := checkServer(info); err != nil {
			windows.CloseHandle(h)
			return nil, fmt.Errorf("ipc: sunucu doğrulanamadı: %w", err)
		}
	}
	return &ClientConn{f: os.NewFile(uintptr(h), name)}, nil
}

// Close bağlantıyı kapatır.
func (c *ClientConn) Close() error { return c.f.Close() }

// Serve istekleri h ile işler; boru kapanınca veya ctx bitince döner.
// Her istek kendi goroutine'inde işlenir.
func (c *ClientConn) Serve(ctx context.Context, h Handler) error {
	var wg sync.WaitGroup
	defer wg.Wait()
	sctx, cancel := context.WithCancel(ctx)
	defer cancel()
	stop := context.AfterFunc(sctx, func() { c.f.Close() })
	defer stop()
	for {
		b, err := readFrame(c.f)
		if err != nil {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			return err
		}
		m, err := protocol.Decode(b)
		if err != nil {
			return err
		}
		if m.Kind != protocol.KindRequest {
			continue
		}
		wg.Add(1)
		go func(m protocol.Message) {
			defer wg.Done()
			res, perr := h(sctx, m.Method, m.Params)
			c.reply(m.ID, res, perr)
		}(m)
	}
}

func (c *ClientConn) reply(id int64, res any, perr *protocol.Error) {
	msg := protocol.Message{Kind: protocol.KindResponse, ID: id}
	if perr != nil {
		msg = protocol.Message{Kind: protocol.KindError, ID: id, Error: perr}
	} else {
		raw, err := json.Marshal(res)
		if err != nil {
			msg = protocol.Message{Kind: protocol.KindError, ID: id, Error: &protocol.Error{Code: protocol.CodeInternal, Message: "Yanıt kodlanamadı"}}
		} else {
			msg.Result = raw
		}
	}
	b, err := protocol.Encode(msg)
	if err != nil {
		return
	}
	c.wmu.Lock()
	defer c.wmu.Unlock()
	_ = writeFrame(c.f, b)
}
