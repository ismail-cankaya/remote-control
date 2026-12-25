package screen

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"

	"remotecontrol/windows-agent/internal/screen/capture"
)

type fakeSink struct {
	msgs    [][]byte
	pending uint64
	state   webrtc.DataChannelState
	fail    bool
}

func (f *fakeSink) Send(p []byte) error {
	if f.fail {
		return errors.New("kapalı")
	}
	f.msgs = append(f.msgs, p)
	return nil
}
func (f *fakeSink) BufferedAmount() uint64              { return f.pending }
func (f *fakeSink) ReadyState() webrtc.DataChannelState { return f.state }
func (f *fakeSink) Close() error                        { return nil }

func TestRecorderFrames(t *testing.T) {
	key := append([]byte{0, 0, 0, 1, 0x67, 1, 0, 0, 0, 1, 0x68, 2, 0, 0, 0, 1, 0x65, 0x88}, bytes.Repeat([]byte{7}, recChunk+10)...)
	p := []byte{0, 0, 0, 1, 0x41, 0x9a}
	f := &fakeSink{state: webrtc.DataChannelStateConnecting}
	r := &recorder{ch: f}
	t0 := time.Unix(100, 0)
	at := func(ms int) time.Time { return t0.Add(time.Duration(ms) * time.Millisecond) }

	r.frame(key, at(0)) // kanal henüz açılmadı
	f.state = webrtc.DataChannelStateOpen
	r.frame(p, at(33)) // anahtar kareden önce
	if len(f.msgs) != 0 {
		t.Fatalf("erken gitti: %d", len(f.msgs))
	}
	r.frame(key, at(100))
	r.frame(p, at(133))
	if len(f.msgs) != 3 || f.msgs[0][0] != recFirst|recKey || f.msgs[1][0] != recLast|recKey || f.msgs[2][0] != recFirst|recLast {
		t.Fatalf("mesajlar yanlış: %d", len(f.msgs))
	}
	if got := append(append([]byte{}, f.msgs[0][recHeader:]...), f.msgs[1][recHeader:]...); !bytes.Equal(got, key) {
		t.Error("parçalar kareyi vermiyor")
	}
	if ms := binary.BigEndian.Uint32(f.msgs[2][1:]); ms != 33 {
		t.Errorf("zaman = %d", ms)
	}
	// Yavaş izleyen: bekleyen birikince atlanır ve sonraki anahtar kareden sürer.
	f.pending = recMaxPending + 1
	r.frame(p, at(166))
	f.pending = 0
	r.frame(p, at(200))
	if len(f.msgs) != 3 {
		t.Fatal("bozuk kare gitti")
	}
	r.frame(key, at(1100))
	if len(f.msgs) != 5 || binary.BigEndian.Uint32(f.msgs[3][1:]) != 1000 {
		t.Fatal("anahtar kareden sürmedi")
	}
}

func TestStreamRecordsOverDataChannel(t *testing.T) {
	s := newTestStream(t, StreamConfig{})
	c := newClient(t)
	connect(t, s, c)
	select {
	case <-c.dc: // input
	case <-time.After(5 * time.Second):
		t.Fatal("bağlanmadı")
	}
	src := newFakeSource()
	defer src.close()
	go s.Pump(src)
	if err := s.StartRecording(); err != nil {
		t.Fatal(err)
	}
	var rec *webrtc.DataChannel
	select {
	case rec = <-c.dc:
	case <-time.After(5 * time.Second):
		t.Fatal("record kanalı açılmadı")
	}
	if rec.Label() != "record" {
		t.Fatalf("kanal = %s", rec.Label())
	}
	got, closed := make(chan []byte, 256), make(chan struct{})
	rec.OnMessage(func(m webrtc.DataChannelMessage) { got <- m.Data })
	rec.OnClose(func() { close(closed) })
	src.feed(nalStream(5))
	src.feed(nalStream(5))
	select {
	case m := <-got:
		if m[0] != recFirst|recLast|recKey || !hasIDR(m[recHeader:]) {
			t.Fatalf("ilk mesaj = % x", m)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("kare gelmedi")
	}
	s.StopRecording()
	select {
	case <-closed:
	case <-time.After(5 * time.Second):
		t.Fatal("kanal kapanmadı")
	}
}

func TestRecordIndicatorCannotBeHidden(t *testing.T) {
	r := newManagerRig(t)
	r.m.d.AllowHiddenIndicator = func() bool { return true }
	owner := &fakeOwner{}
	if err := r.m.Record(owner, true); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("yayınsız = %v", err)
	}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Medium, true); err != nil {
		t.Fatal(err)
	}
	last := func() string { u := r.user.snapshot(); return u[len(u)-1] }
	const (
		off = `screen.indicator {"active":false,"viewer":"Telefon"}`
		on  = `screen.indicator {"active":true,"recording":true,"viewer":"Telefon"}`
	)
	if err := r.m.Elevate(context.Background(), owner, nil); err != nil {
		t.Fatal(err)
	}
	if last() != off {
		t.Fatalf("yönetici bağlantısı göstergesiz olmalı: %s", last())
	}
	if err := r.m.Record(owner, true); err != nil {
		t.Fatal(err)
	}
	if last() != on {
		t.Fatalf("kayıt göstergesi = %s", last())
	}
	r.m.SetWatched(true)
	r.m.SetWatched(false)
	if last() != on {
		t.Fatalf("görüşme bitince gizlendi: %s", last())
	}
	if err := r.m.Record(&fakeOwner{}, false); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("başkası durdurdu: %v", err)
	}
	if err := r.m.Record(owner, false); err != nil {
		t.Fatal(err)
	}
	if last() != off {
		t.Fatalf("kayıt bitince eski hâl = %s", last())
	}
}

type brokenHelper struct{}

func (brokenHelper) Call(context.Context, string, any) (json.RawMessage, error) {
	return nil, errors.New("yanıt yok")
}

func TestRecordRefusedWithoutIndicator(t *testing.T) {
	r := newManagerRig(t)
	owner := &fakeOwner{}
	if _, err := r.m.Start(context.Background(), owner, 0, capture.Medium, false); err != nil {
		t.Fatal(err)
	}
	for _, uh := range []func() UserHelper{func() UserHelper { return nil }, func() UserHelper { return brokenHelper{} }} {
		r.m.d.UserHelper = uh
		if err := r.m.Record(owner, true); !errors.Is(err, ErrNoIndicator) {
			t.Fatalf("göstergesiz kayıt = %v", err)
		}
		r.m.mu.Lock()
		rec := r.m.cur.stream.rec.Load()
		r.m.mu.Unlock()
		if rec != nil {
			t.Fatal("kare yollanıyor")
		}
	}
}
