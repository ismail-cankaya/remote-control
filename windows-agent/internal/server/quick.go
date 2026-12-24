package server

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"errors"
	"fmt"
	"slices"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/balance"
	"remotecontrol/windows-agent/internal/protocol"
)

// Telefondan hızlı işlemler (5.6.7, ADR-0076). Açık Yönetici Modu yetmez: her işlem kendi kanıtını
// taşır. Kanıt ya paroladır ya da telefonun parmak iziyle açılan anahtarının imzasıdır.

const quickNonceTTL = 2 * time.Minute

func init() {
	remotePolicy.Add(authz.Paired, "balance.quick", "balance.quickNonce")
	remotePolicy.Add(authz.Admin, "balance.quickKey")
}

var errQuickProof = errors.New("imza geçersiz")

// quickNonces, kumandaların bir kez kullanılan sayılarıdır.
type quickNonces struct {
	mu   sync.Mutex
	list map[string]quickNonce
}

type quickNonce struct {
	value string
	until time.Time
}

func (q *quickNonces) issue(client string, now time.Time) string {
	v := rand.Text()
	q.mu.Lock()
	defer q.mu.Unlock()
	if q.list == nil {
		q.list = map[string]quickNonce{}
	}
	q.list[client] = quickNonce{v, now.Add(quickNonceTTL)}
	return v
}

// take kumandanın sayısını verir ve siler.
func (q *quickNonces) take(client string, now time.Time) string {
	q.mu.Lock()
	defer q.mu.Unlock()
	n := q.list[client]
	delete(q.list, client)
	if now.After(n.until) {
		return ""
	}
	return n.value
}

type quickParams struct {
	Op      string `json:"op"` // pause, resume, give
	SID     string `json:"sid"`
	Rule    int64  `json:"rule"` // give: 0 bilgisayarın süresi
	Minutes int    `json:"minutes"`

	Signature string `json:"signature"`
	Account   string `json:"account"`
	Password  string `json:"password"`
}

// quickText telefonun imzaladığı metindir; device bu bilgisayarın kimliği.
func quickText(device, nonce string, p quickParams) string {
	return fmt.Sprintf("rc-balance-quick\n%s\n%s\n%s\n%s\n%d\n%d", device, nonce, p.Op, p.SID, p.Rule, p.Minutes)
}

func quickKeyOf(der []byte) (*ecdsa.PublicKey, error) {
	k, err := x509.ParsePKIXPublicKey(der)
	if err != nil {
		return nil, err
	}
	if p, ok := k.(*ecdsa.PublicKey); ok && p.Curve == elliptic.P256() {
		return p, nil
	}
	return nil, errors.New("P-256 anahtarı değil")
}

// quickProof işlemin kanıtını doğrular.
func (s *ControlServer) quickProof(by authz.Subject, p quickParams) error {
	if p.Signature == "" {
		return s.d.Balance.Prove(by.Key(), strings.TrimSpace(p.Account), p.Password)
	}
	nonce := s.quick.take(by.ID, time.Now())
	der, err := s.d.Balance.QuickKey(by.ID)
	if err != nil {
		return err
	}
	sig, err := base64.StdEncoding.DecodeString(p.Signature)
	if err != nil || nonce == "" || der == nil {
		return errQuickProof
	}
	key, err := quickKeyOf(der)
	if err != nil {
		return errQuickProof
	}
	h := sha256.Sum256([]byte(quickText(s.d.ID.DeviceID, nonce, p)))
	if !ecdsa.VerifyASN1(key, h[:], sig) {
		return errQuickProof
	}
	return nil
}

func quickErr(err error) *rpcError {
	if errors.Is(err, errQuickProof) {
		return &rpcError{code: protocol.CodePermissionDenied, message: "Onay doğrulanamadı; yeniden deneyin", data: map[string]string{"reason": "bad_signature"}}
	}
	return nil
}

// quickDo `balance.quick` isteğidir. Başarılı ve reddedilen her deneme günlüğe yazılır.
func (s *ControlServer) quickDo(by authz.Subject, msg protocol.Message) *rpcError {
	var p quickParams
	if err := decodeParams(msg.Params, &p); err != nil {
		return err
	}
	if !slices.Contains([]string{"pause", "resume", "give"}, p.Op) || (p.Op == "give") != (p.Minutes != 0) || p.Op != "give" && p.Rule != 0 {
		return newErr(protocol.CodeInvalidParams, "op pause, resume ya da give (minutes 15, 30, 60) olmalı")
	}
	if len(p.Password) > maxPassword || len(p.Account) > maxAccount || len(p.Signature) > 200 {
		return newErr(protocol.CodeInvalidParams, "kanıt çok uzun")
	}
	m := s.d.Authz
	if m == nil || m.Audit() == nil {
		return elevationErr(authz.ErrAuditUnavailable)
	}
	who := s.accountName(p.SID)
	if who == "" {
		return newErr(protocol.CodeInvalidParams, "hesap bulunamadı")
	}
	detail := who + ": " + map[string]string{"pause": "ara verildi", "resume": "devam ettirildi", "give": fmt.Sprintf("%d dk verildi", p.Minutes)}[p.Op]
	if err := s.quickProof(by, p); err != nil {
		m.Record(by, msg.Method, audit.ResultDenied, detail)
		if e := quickErr(err); e != nil {
			return e
		}
		return s.balanceErr(msg.Method, err)
	}
	var err error
	switch p.Op {
	case "pause", "resume":
		err = s.d.Balance.Pause(p.SID, p.Op == "pause")
	case "give":
		err = s.d.Balance.Give(p.SID, p.Rule, p.Minutes)
	}
	if err != nil {
		return s.balanceErr(msg.Method, err)
	}
	m.Record(by, msg.Method, audit.ResultAllowed, detail)
	return nil
}

func (s *ControlServer) accountName(sid string) string {
	list, err := s.d.Balance.State()
	if err != nil {
		return ""
	}
	if i := slices.IndexFunc(list, func(a balance.AccountState) bool { return a.SID == sid }); i >= 0 {
		return list[i].Name
	}
	return ""
}

// setQuickKey `balance.quickKey`: kumandanın onay anahtarını koyar; boş anahtar kaldırır.
func (s *ControlServer) setQuickKey(by authz.Subject, msg protocol.Message) *rpcError {
	var p struct {
		Key string `json:"key"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return err
	}
	der, err := base64.StdEncoding.DecodeString(p.Key)
	if err == nil && len(der) > 0 {
		_, err = quickKeyOf(der)
	}
	if err != nil || len(der) > 200 {
		return newErr(protocol.CodeInvalidParams, "key P-256 açık anahtarı olmalı")
	}
	if err := s.d.Balance.SetQuickKey(by.ID, der); err != nil {
		return s.balanceErr(msg.Method, err)
	}
	return nil
}
