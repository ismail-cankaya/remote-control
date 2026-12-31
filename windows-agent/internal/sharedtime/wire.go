package sharedtime

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strconv"
	"time"
)

const maxBody = 4 << 10

// errOther: adreste başka bir bilgisayar var.
var errOther = errors.New("sharedtime: sertifika başka")

// report, iki ajanın birbirine yolladığıdır: hesabın o bilgisayarda bugün geçen süresi.
type report struct {
	ID    string `json:"id"`
	Day   string `json:"day,omitempty"`
	Used  int    `json:"usedSeconds"`
	Extra int    `json:"extraSeconds"`
	Gone  bool   `json:"gone,omitempty"` // bağ kaldırıldı
}

func read(r io.Reader) (report, error) {
	var x report
	if err := json.NewDecoder(r).Decode(&x); err != nil {
		return report{}, err
	}
	if !linkID.MatchString(x.ID) || x.Used < 0 || x.Used > maxDay || x.Extra < 0 || x.Extra > maxDay {
		return report{}, ErrInvalid
	}
	if _, err := time.Parse(time.DateOnly, x.Day); err != nil && !x.Gone {
		return report{}, ErrInvalid
	}
	return x, nil
}

func write(w http.ResponseWriter, r report) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(r)
}

// post bildirimi yollar. Sertifika tanıtılandan başkaysa bağlanmaz: anahtar başkasına gitmez.
func post(ctx context.Context, l Link, r report) (report, error) {
	body, err := json.Marshal(r)
	if err != nil {
		return report{}, err
	}
	url := "https://" + net.JoinHostPort(l.Peer.Host, strconv.Itoa(l.Peer.Port)) + Path
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(body))
	if err != nil {
		return report{}, err
	}
	req.Header.Set("Authorization", "Bearer "+l.Key)
	t := &http.Transport{DisableKeepAlives: true, TLSClientConfig: &tls.Config{
		MinVersion:         tls.VersionTLS12,
		InsecureSkipVerify: true, // kendinden imzalı; parmak izi aşağıda denetlenir
		VerifyConnection: func(c tls.ConnectionState) error {
			sum := sha256.Sum256(c.PeerCertificates[0].Raw)
			if hex.EncodeToString(sum[:]) != l.Peer.Fingerprint {
				return errOther
			}
			return nil
		},
	}}
	c := http.Client{Transport: t, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	res, err := c.Do(req)
	if err != nil {
		return report{}, err
	}
	defer res.Body.Close()
	switch res.StatusCode {
	case http.StatusOK:
		out, err := read(io.LimitReader(res.Body, maxBody))
		if err == nil && out.ID != l.ID {
			err = ErrInvalid
		}
		return out, err
	case http.StatusNoContent:
		return report{}, nil
	case http.StatusGone:
		return report{}, errGone
	}
	return report{}, fmt.Errorf("sharedtime: yanıt %d", res.StatusCode)
}
