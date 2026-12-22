package helper

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"testing"

	"remotecontrol/windows-agent/internal/clipboard"
	"remotecontrol/windows-agent/internal/protocol"
)

func TestPanoGörseliParçaParça(t *testing.T) {
	f := &fakeClipboard{}
	changes := clipboard.NewChanges()
	h := WithClipboard(f, changes, slog.New(slog.DiscardHandler), Handler(&fakeOps{}, 1, "u"))
	type chunk struct {
		ID               uint64
		Size             int
		Data             []byte
		Empty, Sensitive bool
	}
	call := func(params string) (c chunk, perr *protocol.Error) {
		r, perr := h(context.Background(), "clipboard.image", json.RawMessage(params))
		b, _ := json.Marshal(r)
		if len(b) > protocol.MaxMessageBytes-1024 {
			t.Fatalf("parça mesaja sığmıyor: %d", len(b))
		}
		_ = json.Unmarshal(b, &c)
		return c, perr
	}
	if c, perr := call(`{"offset":0}`); perr != nil || !c.Empty {
		t.Fatalf("boş = %+v %v", c, perr)
	}
	f.image = clipboard.Image{Sensitive: true}
	if c, perr := call(`{"offset":0}`); perr != nil || !c.Sensitive || c.Data != nil {
		t.Fatalf("hassas = %+v %v", c, perr)
	}
	want := bytes.Repeat([]byte("görsel"), 200_000)
	f.image = clipboard.Image{PNG: want}
	changes.MarkImage()
	f.reads = 0
	var got []byte
	c, perr := call(`{"offset":0}`)
	for {
		if perr != nil || c.Size != len(want) {
			t.Fatalf("%+v %v", perr, c.Size)
		}
		got = append(got, c.Data...)
		if len(got) == c.Size {
			break
		}
		c, perr = call(fmt.Sprintf(`{"id":%d,"offset":%d}`, c.ID, len(got)))
	}
	if !bytes.Equal(got, want) || f.reads != 1 {
		t.Fatalf("aynı=%v okuma=%d", bytes.Equal(got, want), f.reads)
	}
	if _, _ = call(`{"offset":0}`); f.reads != 1 {
		t.Fatal("aynı kopyalama yeniden okundu")
	}
	changes.MarkImage()
	if _, _ = call(`{"offset":0}`); f.reads != 2 {
		t.Fatal("yeni kopyalama okunmadı")
	}
	if _, perr := call(fmt.Sprintf(`{"id":%d,"offset":5}`, c.ID)); perr == nil || perr.Code != protocol.CodeConflict {
		t.Fatalf("eski görselin devamı: %v", perr)
	}
	if _, perr := call(`{"offset":-1}`); perr == nil || perr.Code != protocol.CodeInvalidParams {
		t.Fatalf("geçersiz: %v", perr)
	}
}

func TestPanoyaGörselYazma(t *testing.T) {
	f := &fakeClipboard{}
	h := WithClipboard(f, clipboard.NewChanges(), slog.New(slog.DiscardHandler), Handler(&fakeOps{}, 1, "u"))
	send := func(id string, offset, size int, data string) *protocol.Error {
		b, _ := json.Marshal(map[string]any{"id": id, "offset": offset, "size": size, "data": []byte(data)})
		_, perr := h(context.Background(), "clipboard.setImage", b)
		return perr
	}
	if perr := send("a", 0, 6, "abc"); perr != nil || f.image.PNG != nil {
		t.Fatalf("yarım: %v", perr)
	}
	if perr := send("a", 3, 6, "def"); perr != nil || string(f.image.PNG) != "abcdef" {
		t.Fatalf("%q %v", f.image.PNG, perr)
	}
	if perr := send("a", 0, 6, "abc"); perr != nil {
		t.Fatal(perr)
	}
	for i, perr := range []*protocol.Error{
		send("b", 3, 6, "def"), send("a", 2, 6, "x"), send("a", 3, 6, "defg"), send("a", 3, 6, ""), send("a", 0, 17<<20, "a"), send("", 0, 1, "a"),
	} {
		if perr == nil || perr.Code != protocol.CodeInvalidParams {
			t.Errorf("%d: %v", i, perr)
		}
	}
	f.err = clipboard.ErrUnsupported
	if perr := send("c", 0, 1, "x"); perr == nil || string(perr.Data) != `{"reason":"unsupported"}` {
		t.Fatalf("tür: %+v", perr)
	}
}
