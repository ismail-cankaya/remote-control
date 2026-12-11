// Package pairing, eşleştirme protokolünü uygular: SAS ve taahhüt hesapları (protocol/README.md §6)
// ve ajan tarafındaki eşleştirme oturumu.
package pairing

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"fmt"
)

const (
	commitLabel = "rcontrol-commit-v1"
	sasLabel    = "rcontrol-sas-v1"
)

// Commitment = SHA-256("rcontrol-commit-v1" ‖ Na).
func Commitment(na []byte) [32]byte {
	h := sha256.New()
	h.Write([]byte(commitLabel))
	h.Write(na)
	var out [32]byte
	copy(out[:], h.Sum(nil))
	return out
}

// SAS, iki ekranda karşılaştırılan 6 haneli kodu hesaplar:
// HMAC-SHA256(Na ‖ Nc, "rcontrol-sas-v1" ‖ parmak izi ‖ clientId) → ilk 4 bayt (big-endian) mod 10^6.
func SAS(na, nc []byte, fingerprint [32]byte, clientID string) string {
	key := make([]byte, 0, len(na)+len(nc))
	key = append(append(key, na...), nc...)
	mac := hmac.New(sha256.New, key)
	mac.Write([]byte(sasLabel))
	mac.Write(fingerprint[:])
	mac.Write([]byte(clientID))
	sum := mac.Sum(nil)
	return fmt.Sprintf("%06d", binary.BigEndian.Uint32(sum[:4])%1_000_000)
}
