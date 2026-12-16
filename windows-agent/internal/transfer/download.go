package transfer

import (
	"fmt"
	"net/http"
	"net/url"
	"os"

	"remotecontrol/windows-agent/internal/protocol"
)

// download dosyayı akışla verir; Range, If-Range ve 416'yı http.ServeContent
// üstlenir. ETag boyut + değişiklik zamanıdır: dosya değişince devam eden
// kumanda If-Range ile tam içeriği (200) alır.
func (h *Handler) download(w http.ResponseWriter, r *http.Request) {
	p, err := h.fs.Resolve(r.URL.Query().Get("path"), false)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	f, err := os.Open(p)
	if err != nil {
		writeFsErr(w, err)
		return
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil {
		writeFsErr(w, err)
		return
	}
	if fi.IsDir() {
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Klasör indirilemez")
		return
	}
	hd := w.Header()
	hd.Set("Content-Type", "application/octet-stream")
	hd.Set("ETag", fmt.Sprintf(`"%x-%x"`, fi.Size(), fi.ModTime().UnixNano()))
	hd.Set("Content-Disposition", "attachment; filename*=UTF-8''"+url.PathEscape(fi.Name()))
	http.ServeContent(w, r, fi.Name(), fi.ModTime(), f)
}
