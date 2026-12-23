package server

import (
	"context"
	"encoding/json"
	"errors"

	"remotecontrol/windows-agent/internal/fsops"
	"remotecontrol/windows-agent/internal/protocol"
)

// maxDeletePaths, tek fs.delete isteğindeki en fazla yol (§5.8).
const maxDeletePaths = 500

type deleteResult struct {
	Path string `json:"path"`
	OK   bool   `json:"ok"`
	Code string `json:"code,omitempty"`
}

// fsErr, fsops hatalarını protokol koduna eşler.
func fsErr(err error) (code, msg string) {
	switch {
	case errors.Is(err, fsops.ErrInvalidPath):
		return protocol.CodeInvalidParams, "Geçersiz yol"
	case errors.Is(err, fsops.ErrForbidden):
		return protocol.CodePermissionDenied, "Bu konuma erişim yasak"
	case errors.Is(err, fsops.ErrAccessDenied):
		return protocol.CodePermissionDenied, "Windows erişime izin vermedi"
	case errors.Is(err, fsops.ErrNotFound):
		return protocol.CodeNotFound, "Bulunamadı"
	case errors.Is(err, fsops.ErrExists):
		return protocol.CodeConflict, "Bu adla bir öğe zaten var"
	}
	return protocol.CodeInternal, "Dosya işlemi başarısız"
}

func (c *conn) fsError(method string, err error) *rpcError {
	code, msg := fsErr(err)
	if code == protocol.CodeInternal {
		c.s.d.Log.Error("dosya işlemi başarısız", "method", method, "err", err)
	}
	return newErr(code, msg)
}

func (c *conn) dispatchFS(msg protocol.Message) (any, *rpcError) {
	fs := c.s.d.FS
	if fs == nil {
		return nil, errUnavailable("Dosya erişimi bu cihazda yok")
	}
	var p struct {
		Path       string   `json:"path"`
		Query      string   `json:"query"`
		ShowHidden bool     `json:"showHidden"`
		NewName    string   `json:"newName"`
		Paths      []string `json:"paths"`
		Permanent  bool     `json:"permanent"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	switch msg.Method {
	case "fs.roots":
		roots, err := fs.Roots()
		if err != nil {
			return nil, c.fsError(msg.Method, err)
		}
		if roots == nil {
			roots = []fsops.Root{}
		}
		return map[string]any{"separator": `\`, "roots": roots}, nil
	case "fs.list":
		l, err := fs.List(p.Path, p.ShowHidden)
		if err != nil {
			return nil, c.fsError(msg.Method, err)
		}
		return fitListing(l, protocol.MaxMessageBytes), nil
	case "fs.search":
		ctx, done := c.beginSearch()
		defer done()
		res, err := fs.Search(ctx, p.Path, p.Query, p.ShowHidden)
		if errors.Is(err, context.Canceled) {
			return nil, errUnavailable("Arama durduruldu")
		}
		if err != nil {
			return nil, c.fsError(msg.Method, err)
		}
		return fitSearch(res, protocol.MaxMessageBytes), nil
	case "fs.stat":
		e, err := fs.Stat(p.Path)
		if err != nil {
			return nil, c.fsError(msg.Method, err)
		}
		path, err := fs.ResolveEntry(p.Path, false)
		if err != nil {
			path = p.Path // sürücü kökü
		}
		return struct {
			fsops.Entry
			Path string `json:"path"`
		}{e, path}, nil
	case "fs.mkdir":
		if err := fs.Mkdir(p.Path); err != nil {
			return nil, c.fsError(msg.Method, err)
		}
		c.s.d.Log.Info("klasör oluşturuldu", "path", p.Path, "by", c.requesterName())
		return struct{}{}, nil
	case "fs.rename":
		np, err := fs.Rename(p.Path, p.NewName)
		if err != nil {
			return nil, c.fsError(msg.Method, err)
		}
		c.s.d.Log.Info("ad değiştirildi", "from", p.Path, "to", np, "by", c.requesterName())
		return map[string]any{"path": np}, nil
	case "fs.delete":
		if len(p.Paths) == 0 || len(p.Paths) > maxDeletePaths {
			return nil, newErr(protocol.CodeInvalidParams, "paths 1-500 yol içermeli")
		}
		if p.Permanent {
			return c.deletePermanent(p.Paths), nil
		}
		return c.recycle(p.Paths)
	}
	return nil, newErr(protocol.CodeUnknownMethod, "bilinmeyen metot: "+msg.Method)
}

// envelopeReserve, yanıt zarfı (`id`, `result`) için ayrılan pay.
const envelopeReserve = 4 << 10

// fitListing, listeyi tek mesaja (§1, en çok max bayt) sığacak kadar keser ve
// kesildiyse Truncated işaretler: uzun adlı çok girdili klasörde (ör. WinSxS)
// 10 000 girdi 1 MiB'yi aşabilir.
func fitListing(l fsops.Listing, max int) fsops.Listing {
	n := fitPrefix(len(l.Entries), max, func(n int) any {
		return fsops.Listing{Path: l.Path, Entries: l.Entries[:n], Truncated: true}
	})
	if n < len(l.Entries) {
		l.Entries, l.Truncated = l.Entries[:n], true
	}
	return l
}

// fitSearch, arama sonucunu fitListing gibi tek mesaja sığdırır.
func fitSearch(r fsops.SearchResult, max int) fsops.SearchResult {
	n := fitPrefix(len(r.Entries), max, func(n int) any {
		return fsops.SearchResult{Entries: r.Entries[:n], Truncated: true}
	})
	if n < len(r.Entries) {
		r.Entries, r.Truncated = r.Entries[:n], true
	}
	return r
}

// fitPrefix, JSON'u max bayta sığan en uzun önekin boyunu bulur (ikili arama).
func fitPrefix(count, max int, body func(n int) any) int {
	fits := func(n int) bool {
		b, _ := json.Marshal(body(n))
		return len(b) <= max-envelopeReserve
	}
	if fits(count) {
		return count
	}
	lo, hi := 0, count
	for lo < hi {
		mid := (lo + hi + 1) / 2
		if fits(mid) {
			lo = mid
		} else {
			hi = mid - 1
		}
	}
	return lo
}

// beginSearch, bu bağlantının süren aramasını durdurur ve yenisinin bağlamını verir.
func (c *conn) beginSearch() (context.Context, context.CancelFunc) {
	ctx, cancel := context.WithCancel(c.ctx)
	c.mu.Lock()
	prev := c.searchCancel
	c.searchCancel = cancel
	c.mu.Unlock()
	if prev != nil {
		prev()
	}
	return ctx, cancel
}

func (c *conn) deletePermanent(paths []string) any {
	out := make([]deleteResult, len(paths))
	for i, p := range paths {
		out[i] = deleteResult{Path: p, OK: true}
		if err := c.s.d.FS.DeletePermanent(p); err != nil {
			out[i].OK = false
			out[i].Code, _ = fsErr(err)
			continue
		}
		c.s.d.Log.Info("kalıcı silindi", "path", p, "by", c.requesterName())
	}
	return map[string]any{"results": out}
}

// recycle yolları çözer ve geri dönüşüm için oturum yardımcısına verir.
// Oturum yoksa istek bütünüyle "unavailable" olur; ajan kendiliğinden kalıcı
// silmez (ADR-0023). Yasak/geçersiz yollar yardımcıya hiç gitmez.
func (c *conn) recycle(paths []string) (any, *rpcError) {
	if c.s.helper() == nil {
		return nil, &rpcError{code: protocol.CodeUnavailable, message: "Kullanıcı oturumu açık değil; Geri Dönüşüm Kutusu kullanılamıyor",
			data: map[string]string{"reason": "no_session"}}
	}
	out := make([]deleteResult, len(paths))
	var send []string
	var idx []int
	for i, p := range paths {
		out[i] = deleteResult{Path: p}
		r, err := c.s.d.FS.ResolveEntry(p, true)
		if err != nil {
			out[i].Code, _ = fsErr(err)
			continue
		}
		send = append(send, r)
		idx = append(idx, i)
	}
	if len(send) > 0 {
		raw, rerr := c.helperCall(c.ctx, "fs.recycle", map[string]any{"paths": send})
		if rerr != nil {
			return nil, rerr
		}
		var res struct {
			Results []deleteResult `json:"results"`
		}
		if err := json.Unmarshal(raw, &res); err != nil || len(res.Results) != len(send) {
			c.s.d.Log.Error("fs.recycle yanıtı beklenmeyen biçimde", "err", err)
			return nil, errUnavailable("Oturum yardımcısı beklenmeyen yanıt verdi")
		}
		for j, r := range res.Results {
			i := idx[j]
			out[i].OK, out[i].Code = r.OK, r.Code
			if r.OK {
				c.s.d.Log.Info("geri dönüşüme gönderildi", "path", send[j], "by", c.requesterName())
			}
		}
	}
	return map[string]any{"results": out}, nil
}
