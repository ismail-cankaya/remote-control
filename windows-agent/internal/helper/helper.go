// Package helper, kullanıcı oturumunda çalışan rc-session yardımcısının
// işlerini (kilit, oturumu kapatma, ses, medya tuşları, aktif pencere) servisin
// boru isteklerine bağlar (protocol/README.md §8).
package helper

import (
	"context"
	"encoding/json"
	"strconv"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// Ops, oturumdaki işletim sistemi işlemleridir.
type Ops interface {
	Lock() error
	Logoff(force bool) error
	Volume() (volume int, muted bool, err error)
	SetVolume(volume int) error
	SetMuted(muted bool) error
	MediaKey(vk uint16) error
	ActiveWindow() string
}

// MediaKeys, audio.mediaKey anahtarlarının sanal tuş kodlarıdır.
var MediaKeys = map[string]uint16{
	"playPause": 0xB3, // VK_MEDIA_PLAY_PAUSE
	"next":      0xB0, // VK_MEDIA_NEXT_TRACK
	"previous":  0xB1, // VK_MEDIA_PREV_TRACK
	"stop":      0xB2, // VK_MEDIA_STOP
}

// logoffDelay, session.logoff yanıtı servise ulaşsın diye beklenen süredir.
var logoffDelay = 500 * time.Millisecond

type sessionInfo struct {
	SessionID    uint32  `json:"sessionId"`
	User         string  `json:"user"`
	ActiveWindow *string `json:"activeWindow"`
}

type audioState struct {
	Volume int  `json:"volume"`
	Muted  bool `json:"muted"`
}

func invalid(msg string) *protocol.Error {
	return &protocol.Error{Code: protocol.CodeInvalidParams, Message: msg}
}

func unavailable(msg string) *protocol.Error {
	return &protocol.Error{Code: protocol.CodeUnavailable, Message: msg}
}

func fields(params json.RawMessage) (map[string]json.RawMessage, *protocol.Error) {
	var m map[string]json.RawMessage
	if err := json.Unmarshal(params, &m); err != nil || m == nil {
		return nil, invalid("Parametreler nesne olmalı")
	}
	return m, nil
}

func boolField(m map[string]json.RawMessage, key string, required bool) (bool, *protocol.Error) {
	raw, ok := m[key]
	if !ok {
		if required {
			return false, invalid(key + " gerekli")
		}
		return false, nil
	}
	switch string(raw) {
	case "true":
		return true, nil
	case "false":
		return false, nil
	}
	return false, invalid(key + " true/false olmalı")
}

// Handler, servisten gelen istekleri ops ile işler.
func Handler(ops Ops, sessionID uint32, user string) ipc.Handler {
	state := func() (any, *protocol.Error) {
		v, m, err := ops.Volume()
		if err != nil {
			return nil, unavailable("Ses aygıtına erişilemedi")
		}
		return audioState{Volume: v, Muted: m}, nil
	}
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		m, perr := fields(params)
		if perr != nil {
			return nil, perr
		}
		switch method {
		case "session.info":
			info := sessionInfo{SessionID: sessionID, User: user}
			if w := ops.ActiveWindow(); w != "" {
				info.ActiveWindow = &w
			}
			return info, nil
		case "session.lock":
			if err := ops.Lock(); err != nil {
				return nil, unavailable("Bilgisayar kilitlenemedi")
			}
			return struct{}{}, nil
		case "session.logoff":
			force, perr := boolField(m, "force", false)
			if perr != nil {
				return nil, perr
			}
			time.AfterFunc(logoffDelay, func() { _ = ops.Logoff(force) })
			return struct{}{}, nil
		case "audio.get":
			return state()
		case "audio.set":
			raw, ok := m["volume"]
			if !ok {
				return nil, invalid("volume gerekli")
			}
			v, err := strconv.Atoi(string(raw))
			if err != nil || v < 0 || v > 100 {
				return nil, invalid("volume 0-100 arasında tam sayı olmalı")
			}
			if err := ops.SetVolume(v); err != nil {
				return nil, unavailable("Ses aygıtına erişilemedi")
			}
			return state()
		case "audio.mute":
			muted, perr := boolField(m, "muted", true)
			if perr != nil {
				return nil, perr
			}
			if err := ops.SetMuted(muted); err != nil {
				return nil, unavailable("Ses aygıtına erişilemedi")
			}
			return state()
		case "audio.mediaKey":
			var key string
			if raw, ok := m["key"]; !ok || json.Unmarshal(raw, &key) != nil {
				return nil, invalid("key gerekli")
			}
			vk, ok := MediaKeys[key]
			if !ok {
				return nil, invalid("Bilinmeyen medya tuşu")
			}
			if err := ops.MediaKey(vk); err != nil {
				return nil, unavailable("Medya tuşu gönderilemedi")
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "Bilinmeyen metot: " + method}
	}
}

// Run boruya bağlanır ve istekleri boru kapanana veya ctx bitene kadar işler.
func Run(ctx context.Context, pipe string, h ipc.Handler, checkServer func(ipc.ServerInfo) error) error {
	c, err := ipc.Dial(pipe, checkServer)
	if err != nil {
		return err
	}
	defer c.Close()
	return c.Serve(ctx, h)
}
