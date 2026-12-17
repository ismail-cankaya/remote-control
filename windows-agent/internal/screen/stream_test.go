package screen

import (
	"encoding/json"
	"errors"
	"io"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"
)

// nalStream: SPS, PPS, IDR, P, P... Annex-B; parçalara bölünmüş olarak gelir.
func nalStream(frames int) []byte {
	sc := []byte{0, 0, 0, 1}
	sps := []byte{0x67, 0x42, 0xe0, 0x1f, 0xda, 0x01, 0x40, 0x16, 0xe8}
	pps := []byte{0x68, 0xce, 0x3c, 0x80}
	var b []byte
	for i := 0; i < frames; i++ {
		if i%30 == 0 {
			b = append(b, sc...)
			b = append(b, sps...)
			b = append(b, sc...)
			b = append(b, pps...)
			b = append(b, sc...)
			b = append(b, 0x65, 0x88, 0x84, 0x00, 0x33, 0xff)
		} else {
			b = append(b, sc...)
			b = append(b, 0x41, 0x9a, 0x02, byte(i), 0x11)
		}
	}
	return b
}

// fakeSource: video parçalarını ve olayları sırayla verir, sonra kapanana kadar bekler.
type fakeSource struct {
	frames chan frame
	closed chan struct{}
	once   sync.Once
}

type frame struct {
	kind byte
	p    []byte
}

func newFakeSource() *fakeSource {
	return &fakeSource{frames: make(chan frame, 1024), closed: make(chan struct{})}
}

func (f *fakeSource) Next() (byte, []byte, error) {
	select {
	case fr := <-f.frames:
		return fr.kind, fr.p, nil
	case <-f.closed:
		return 0, nil, io.EOF
	}
}

func (f *fakeSource) close() { f.once.Do(func() { close(f.closed) }) }

// feed, Annex-B akışını rastgele sınırlarla (7 baytlık) parçalayıp verir.
func (f *fakeSource) feed(b []byte) {
	for len(b) > 0 {
		n := min(7, len(b))
		f.frames <- frame{0x01, b[:n]}
		b = b[n:]
	}
}

type client struct {
	pc     *webrtc.PeerConnection
	rtp    chan struct{}
	dc     chan *webrtc.DataChannel
	states chan webrtc.PeerConnectionState
}

func newClient(t *testing.T) *client {
	t.Helper()
	se := webrtc.SettingEngine{}
	se.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	pc, err := webrtc.NewAPI(webrtc.WithSettingEngine(se)).NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { pc.Close() })
	c := &client{pc: pc, rtp: make(chan struct{}, 1), dc: make(chan *webrtc.DataChannel, 1), states: make(chan webrtc.PeerConnectionState, 16)}
	pc.OnTrack(func(tr *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		for {
			if _, _, err := tr.ReadRTP(); err != nil {
				return
			}
			select {
			case c.rtp <- struct{}{}:
			default:
			}
		}
	})
	pc.OnDataChannel(func(d *webrtc.DataChannel) {
		d.OnOpen(func() { c.dc <- d })
	})
	return c
}

// connect: ajan teklifi → istemci cevabı (toplama bitince) → ajan Answer.
func connect(t *testing.T, s *Stream, c *client) {
	t.Helper()
	offer, err := s.Offer()
	if err != nil {
		t.Fatal(err)
	}
	if err := c.pc.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeOffer, SDP: offer}); err != nil {
		t.Fatal(err)
	}
	ans, err := c.pc.CreateAnswer(nil)
	if err != nil {
		t.Fatal(err)
	}
	done := webrtc.GatheringCompletePromise(c.pc)
	if err := c.pc.SetLocalDescription(ans); err != nil {
		t.Fatal(err)
	}
	<-done
	if err := s.Answer(c.pc.LocalDescription().SDP); err != nil {
		t.Fatal(err)
	}
}

func newTestStream(t *testing.T, cfg StreamConfig) *Stream {
	t.Helper()
	s, err := NewStream(cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.Close() })
	return s
}

func TestOfferHasH264AndDataChannelAndCandidates(t *testing.T) {
	s := newTestStream(t, StreamConfig{})
	sdp, err := s.Offer()
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"m=video", "H264/90000", "profile-level-id=42e01f", "packetization-mode=1", "m=application", "a=candidate", "a=end-of-candidates"} {
		if !strings.Contains(sdp, want) {
			t.Errorf("SDP'de %q yok:\n%s", want, sdp)
		}
	}
	if strings.Contains(sdp, "VP8") || strings.Contains(sdp, "opus") {
		t.Errorf("başka codec var:\n%s", sdp)
	}
}

func TestAnswerRejectsGarbage(t *testing.T) {
	s := newTestStream(t, StreamConfig{})
	if _, err := s.Offer(); err != nil {
		t.Fatal(err)
	}
	if err := s.Answer("bu bir SDP değil"); !errors.Is(err, ErrBadSDP) {
		t.Fatalf("err = %v, want ErrBadSDP", err)
	}
}

func TestVideoReachesPeer(t *testing.T) {
	s := newTestStream(t, StreamConfig{})
	c := newClient(t)
	connect(t, s, c)
	src := newFakeSource()
	defer src.close()
	go s.Pump(src)
	stop := make(chan struct{})
	defer close(stop)
	go func() {
		for {
			select {
			case <-stop:
				return
			default:
			}
			src.feed(nalStream(30))
			time.Sleep(100 * time.Millisecond)
		}
	}()
	select {
	case <-c.rtp:
	case <-time.After(5 * time.Second):
		t.Fatal("2 sn içinde RTP gelmedi")
	}
}

func TestInputMessagesForwarded(t *testing.T) {
	got := make(chan string, 8)
	s := newTestStream(t, StreamConfig{OnInput: func(b []byte) { got <- string(b) }})
	c := newClient(t)
	connect(t, s, c)
	var dc *webrtc.DataChannel
	select {
	case dc = <-c.dc:
	case <-time.After(5 * time.Second):
		t.Fatal("DataChannel açılmadı")
	}
	if dc.Label() != "input" || !dc.Ordered() {
		t.Fatalf("kanal = %s ordered=%v", dc.Label(), dc.Ordered())
	}
	msgs := []string{`{"t":"move","x":0.1,"y":0.1}`, `{"t":"button","b":"left","down":true}`, `{"t":"button","b":"left","down":false}`}
	for _, m := range msgs {
		if err := dc.SendText(m); err != nil {
			t.Fatal(err)
		}
	}
	for i, want := range msgs {
		select {
		case m := <-got:
			if m != want {
				t.Fatalf("%d: %s, want %s", i, m, want)
			}
		case <-time.After(3 * time.Second):
			t.Fatalf("%d. mesaj gelmedi", i)
		}
	}
}

func TestHelperEventsForwarded(t *testing.T) {
	type ev struct {
		name string
		data string
	}
	got := make(chan ev, 4)
	s := newTestStream(t, StreamConfig{OnHelperEvent: func(name string, data json.RawMessage) { got <- ev{name, string(data)} }})
	src := newFakeSource()
	done := make(chan struct{})
	go func() { s.Pump(src); close(done) }()
	src.frames <- frame{0x02, []byte(`{"event":"desktopChanged","data":{"secure":true}}`)}
	src.frames <- frame{0x02, []byte(`bozuk`)}
	src.frames <- frame{0x02, []byte(`{"event":"elevationRequired","data":{"reason":"secure_desktop"}}`)}
	for _, want := range []ev{{"desktopChanged", `{"secure":true}`}, {"elevationRequired", `{"reason":"secure_desktop"}`}} {
		select {
		case e := <-got:
			if e != want {
				t.Fatalf("olay = %+v, want %+v", e, want)
			}
		case <-time.After(2 * time.Second):
			t.Fatal("olay gelmedi")
		}
	}
	src.close()
	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatal("Pump kaynak kapanınca dönmedi")
	}
}

func TestPeerCloseReportsClosedState(t *testing.T) {
	states := make(chan webrtc.PeerConnectionState, 16)
	s := newTestStream(t, StreamConfig{OnState: func(st webrtc.PeerConnectionState) { states <- st }})
	c := newClient(t)
	connect(t, s, c)
	wait := func(want ...webrtc.PeerConnectionState) {
		t.Helper()
		deadline := time.After(15 * time.Second)
		for {
			select {
			case st := <-states:
				for _, w := range want {
					if st == w {
						return
					}
				}
			case <-deadline:
				t.Fatalf("%v durumu gelmedi", want)
			}
		}
	}
	wait(webrtc.PeerConnectionStateConnected)
	_ = s.Close()
	wait(webrtc.PeerConnectionStateClosed)
}

func TestSplitterGroupsParameterSetsWithFrame(t *testing.T) {
	var samples [][]byte
	sp := &auSplitter{emit: func(au []byte) { samples = append(samples, append([]byte(nil), au...)) }}
	data := nalStream(3)
	for i := 0; i < len(data); i += 5 {
		sp.write(data[i:min(i+5, len(data))])
	}
	sp.flush()
	if len(samples) != 3 {
		t.Fatalf("örnek sayısı = %d", len(samples))
	}
	// İlk örnek SPS + PPS + IDR içerir.
	if samples[0][4] != 0x67 || !strings.Contains(string(samples[0]), string([]byte{0, 0, 0, 1, 0x68})) || !strings.Contains(string(samples[0]), string([]byte{0, 0, 0, 1, 0x65})) {
		t.Fatalf("ilk örnek = % x", samples[0])
	}
	if samples[1][4] != 0x41 {
		t.Fatalf("ikinci örnek = % x", samples[1])
	}
}

// Bir karenin ikinci dilimi (first_mb_in_slice != 0) aynı örnekte kalır.
func TestSplitterKeepsSlicesOfOneFrame(t *testing.T) {
	var samples [][]byte
	sp := &auSplitter{emit: func(au []byte) { samples = append(samples, append([]byte(nil), au...)) }}
	sc := []byte{0, 0, 0, 1}
	var b []byte
	b = append(append(b, sc...), 0x41, 0x9a, 0x01) // first_mb = 0
	b = append(append(b, sc...), 0x41, 0x40, 0x02) // first_mb != 0 (ilk bit 0)
	b = append(append(b, sc...), 0x41, 0x9a, 0x03) // yeni kare
	sp.write(b)
	sp.flush()
	if len(samples) != 2 || len(samples[0]) != 14 {
		t.Fatalf("örnekler = % x", samples)
	}
}
