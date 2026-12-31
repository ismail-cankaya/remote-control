package sharedtime

import (
	"time"

	"remotecontrol/windows-agent/internal/db"
)

var schema = []string{`CREATE TABLE shared_time (
	id TEXT PRIMARY KEY,
	sid TEXT NOT NULL,
	key TEXT NOT NULL,
	peer TEXT NOT NULL,
	name TEXT NOT NULL,
	host TEXT NOT NULL,
	port INTEGER NOT NULL,
	fingerprint TEXT NOT NULL,
	day TEXT NOT NULL,
	used INTEGER NOT NULL, -- saniye
	extra INTEGER NOT NULL,
	seen INTEGER NOT NULL -- unix saniye, 0: hiç
) WITHOUT ROWID`}

func load(d *db.DB) ([]*Link, error) {
	rows, err := d.Query(`SELECT id, sid, key, peer, name, host, port, fingerprint, day, used, extra, seen FROM shared_time ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []*Link
	for rows.Next() {
		var l Link
		var seen int64
		if err := rows.Scan(&l.ID, &l.SID, &l.Key, &l.Peer.ID, &l.Peer.Name, &l.Peer.Host, &l.Peer.Port, &l.Peer.Fingerprint,
			&l.Use.Day, &l.Use.UsedSeconds, &l.Use.ExtraSeconds, &seen); err != nil {
			return nil, err
		}
		if seen > 0 {
			l.Seen = time.Unix(seen, 0)
		}
		out = append(out, &l)
	}
	return out, rows.Err()
}

func save(d *db.DB, links []*Link) error {
	tx, err := d.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(`DELETE FROM shared_time`); err != nil {
		return err
	}
	for _, l := range links {
		seen := int64(0)
		if !l.Seen.IsZero() {
			seen = l.Seen.Unix()
		}
		if _, err := tx.Exec(`INSERT INTO shared_time (id, sid, key, peer, name, host, port, fingerprint, day, used, extra, seen) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			l.ID, l.SID, l.Key, l.Peer.ID, l.Peer.Name, l.Peer.Host, l.Peer.Port, l.Peer.Fingerprint,
			l.Use.Day, l.Use.UsedSeconds, l.Use.ExtraSeconds, seen); err != nil {
			return err
		}
	}
	return tx.Commit()
}
