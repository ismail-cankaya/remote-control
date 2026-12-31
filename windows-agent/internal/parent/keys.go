package parent

import (
	"database/sql"
	"errors"
	"slices"

	"remotecontrol/windows-agent/internal/authz"
)

// Telefonların onay anahtarları (ADR-0076, ADR-0114). Anahtar balance_quick'te, onu tanıtan parola
// approve_keys'te durur. Eski sürüm yalnız ilkini bilir: orada değişen anahtarın kanıtı geçmez.
const keySchema = `CREATE TABLE approve_keys (
	client TEXT PRIMARY KEY,
	key BLOB NOT NULL,
	grade INTEGER NOT NULL,
	who TEXT NOT NULL
) WITHOUT ROWID`

// QuickKey kumandanın kayıtlı onay anahtarıdır (SPKI); yoksa nil.
func (s *Service) QuickKey(client string) ([]byte, error) {
	var key []byte
	err := s.o.DB.QueryRow(`SELECT key FROM balance_quick WHERE client = ?`, client).Scan(&key)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	return key, err
}

// SetQuickKey anahtarı ve onu tanıtan kanıtı değiştirir; boş key ikisini de siler.
func (s *Service) SetQuickKey(client string, key []byte, g authz.Grant) error {
	tx, err := s.o.DB.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, t := range []string{"balance_quick", "approve_keys"} {
		if _, err := tx.Exec(`DELETE FROM `+t+` WHERE client = ?`, client); err != nil {
			return err
		}
	}
	if len(key) > 0 {
		if _, err := tx.Exec(`INSERT INTO balance_quick (client, key) VALUES (?, ?)`, client, key); err != nil {
			return err
		}
		if _, err := tx.Exec(`INSERT INTO approve_keys (client, key, grade, who) VALUES (?, ?, ?, ?)`, client, key, int(g.Grade), g.Who); err != nil {
			return err
		}
	}
	return tx.Commit()
}

// KeyGrant kumandanın anahtarını tanıtan paroladır. Anahtar yoksa ya da o hesap artık onay veremiyorsa
// boştur.
func (s *Service) KeyGrant(client string) authz.Grant {
	var g authz.Grant
	err := s.o.DB.QueryRow(`SELECT a.grade, a.who FROM approve_keys a JOIN balance_quick q ON q.client = a.client AND q.key = a.key
		WHERE a.client = ?`, client).Scan(&g.Grade, &g.Who)
	if err != nil {
		return authz.Grant{}
	}
	if g.Grade == authz.GradeAdmin {
		list, err := s.o.Accounts()
		ok := err == nil && slices.ContainsFunc(list, func(a Account) bool { return a.SID == g.Who && a.Admin })
		if !ok || s.o.Limits.Limited(g.Who) && (s.Set() || !s.o.Limits.Shared(g.Who)) {
			return authz.Grant{}
		}
	}
	return g
}

// KeyProves: kumandanın anahtarı Prove'un istediği parolanın yerine geçer.
func (s *Service) KeyProves(client string) bool {
	need := authz.GradeAdmin
	if s.Set() {
		need = authz.GradeParent
	}
	return s.KeyGrant(client).Grade >= need
}

// reproveKeys ebeveyn parolası değişince eskisiyle tanıtılmış anahtarları geçersiz kılar. Yeni parolayı
// koyan kumanda onu bildiği için anahtarı sürer.
func (s *Service) reproveKeys(client string, set bool) error {
	if set && client != "" {
		if _, err := s.o.DB.Exec(`UPDATE approve_keys SET grade = ?, who = '' WHERE client = ?`, int(authz.GradeParent), client); err != nil {
			return err
		}
	} else {
		client = ""
	}
	_, err := s.o.DB.Exec(`DELETE FROM approve_keys WHERE grade = ? AND client <> ?`, int(authz.GradeParent), client)
	return err
}
