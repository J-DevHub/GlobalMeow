package store

import (
	"database/sql"
	"encoding/json"
	"os"
	"path/filepath"
	"time"

	"github.com/google/uuid"
	_ "modernc.org/sqlite"

	"globalmeow-server/internal/config"
	"globalmeow-server/internal/crypto"
)

type Store struct {
	DB *sql.DB
}

func Open(cfg config.Config) (*Store, error) {
	if err := os.MkdirAll(cfg.DataDir, 0o755); err != nil {
		return nil, err
	}
	if err := os.MkdirAll(cfg.AvatarDir, 0o755); err != nil {
		return nil, err
	}
	dsn := cfg.DBPath + "?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_pragma=foreign_keys(ON)"
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(4)

	s := &Store{DB: db}
	if err := s.migrate(); err != nil {
		_ = db.Close()
		return nil, err
	}
	if err := s.ensureAdmin(cfg.AdminEmail, cfg.AdminPassword); err != nil {
		_ = db.Close()
		return nil, err
	}
	return s, nil
}

func (s *Store) Close() error {
	return s.DB.Close()
}

func (s *Store) migrate() error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS users (
			id TEXT PRIMARY KEY,
			email TEXT NOT NULL UNIQUE,
			password_hash TEXT NOT NULL,
			nickname TEXT NOT NULL,
			bio TEXT NOT NULL DEFAULT '',
			avatar_file TEXT NOT NULL DEFAULT '',
			role TEXT NOT NULL DEFAULT 'user',
			status TEXT NOT NULL DEFAULT 'active',
			ban_reason TEXT NOT NULL DEFAULT '',
			email_verified_at INTEGER,
			leaderboard_visible INTEGER NOT NULL DEFAULT 1,
			created_at INTEGER NOT NULL,
			last_login_at INTEGER
		);`,
		`CREATE TABLE IF NOT EXISTS email_verifications (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			email TEXT NOT NULL,
			purpose TEXT NOT NULL,
			code_hash TEXT NOT NULL,
			attempts INTEGER NOT NULL DEFAULT 0,
			expires_at INTEGER NOT NULL,
			used_at INTEGER,
			created_ip TEXT NOT NULL DEFAULT '',
			created_at INTEGER NOT NULL
		);`,
		`CREATE INDEX IF NOT EXISTS idx_ev_email_purpose ON email_verifications(email, purpose, created_at DESC);`,
		`CREATE TABLE IF NOT EXISTS refresh_tokens (
			id TEXT PRIMARY KEY,
			user_id TEXT NOT NULL,
			device_id TEXT NOT NULL DEFAULT '',
			device_name TEXT NOT NULL DEFAULT '',
			token_hash TEXT NOT NULL UNIQUE,
			expires_at INTEGER NOT NULL,
			revoked_at INTEGER,
			created_at INTEGER NOT NULL,
			FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
		);`,
		`CREATE TABLE IF NOT EXISTS subscriptions (
			id TEXT PRIMARY KEY,
			user_id TEXT NOT NULL UNIQUE,
			plan_code TEXT NOT NULL,
			status TEXT NOT NULL,
			starts_at INTEGER NOT NULL,
			expires_at INTEGER,
			source TEXT NOT NULL DEFAULT 'admin_grant',
			note TEXT NOT NULL DEFAULT '',
			updated_by TEXT NOT NULL DEFAULT '',
			updated_at INTEGER NOT NULL,
			FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
		);`,
		`CREATE TABLE IF NOT EXISTS sync_records (
			seq INTEGER PRIMARY KEY AUTOINCREMENT,
			user_id TEXT NOT NULL,
			namespace TEXT NOT NULL,
			lang_code TEXT NOT NULL DEFAULT 'en',
			entity_id TEXT NOT NULL,
			updated_at INTEGER NOT NULL,
			deleted INTEGER NOT NULL DEFAULT 0,
			schema_version INTEGER NOT NULL DEFAULT 1,
			payload_blob TEXT NOT NULL,
			UNIQUE(user_id, namespace, lang_code, entity_id),
			FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
		);`,
		`CREATE INDEX IF NOT EXISTS idx_sync_user_seq ON sync_records(user_id, seq);`,
		`CREATE TABLE IF NOT EXISTS user_daily_scores (
			user_id TEXT NOT NULL,
			lang_code TEXT NOT NULL DEFAULT 'en',
			date TEXT NOT NULL,
			new_count INTEGER NOT NULL DEFAULT 0,
			review_count INTEGER NOT NULL DEFAULT 0,
			correct_count INTEGER NOT NULL DEFAULT 0,
			streak_days INTEGER NOT NULL DEFAULT 0,
			updated_at INTEGER NOT NULL,
			PRIMARY KEY(user_id, lang_code, date),
			FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
		);`,
		`CREATE TABLE IF NOT EXISTS friendships (
			id TEXT PRIMARY KEY,
			requester_id TEXT NOT NULL,
			addressee_id TEXT NOT NULL,
			status TEXT NOT NULL,
			created_at INTEGER NOT NULL,
			updated_at INTEGER NOT NULL,
			UNIQUE(requester_id, addressee_id),
			FOREIGN KEY(requester_id) REFERENCES users(id) ON DELETE CASCADE,
			FOREIGN KEY(addressee_id) REFERENCES users(id) ON DELETE CASCADE
		);`,
		`CREATE TABLE IF NOT EXISTS admin_audit_logs (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			admin_id TEXT NOT NULL,
			action TEXT NOT NULL,
			target_user_id TEXT NOT NULL DEFAULT '',
			detail_json TEXT NOT NULL DEFAULT '{}',
			ip TEXT NOT NULL DEFAULT '',
			created_at INTEGER NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS system_settings (
			key TEXT PRIMARY KEY,
			value TEXT NOT NULL,
			updated_at INTEGER NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS vip_tokens (
			code TEXT PRIMARY KEY,
			duration_days INTEGER NOT NULL,
			status TEXT NOT NULL DEFAULT 'unused',
			batch_note TEXT NOT NULL DEFAULT '',
			created_by TEXT NOT NULL DEFAULT '',
			created_at INTEGER NOT NULL,
			used_by TEXT NOT NULL DEFAULT '',
			used_at INTEGER
		);`,
		`CREATE INDEX IF NOT EXISTS idx_vip_tokens_status ON vip_tokens(status, created_at DESC);`,
	}
	for _, stmt := range stmts {
		if _, err := s.DB.Exec(stmt); err != nil {
			return err
		}
	}
	return nil
}

func (s *Store) ensureAdmin(email, password string) error {
	var count int
	if err := s.DB.QueryRow(`SELECT COUNT(*) FROM users WHERE email = ?`, email).Scan(&count); err != nil {
		return err
	}
	if count > 0 {
		return nil
	}
	hash, err := crypto.HashPassword(password)
	if err != nil {
		return err
	}
	now := time.Now().UnixMilli()
	_, err = s.DB.Exec(
		`INSERT INTO users(id, email, password_hash, nickname, role, status, email_verified_at, leaderboard_visible, created_at)
		 VALUES(?, ?, ?, ?, 'admin', 'active', ?, 0, ?)`,
		"u_"+uuid.NewString(), email, hash, "管理员", now, now,
	)
	return err
}

func (s *Store) GetSetting(key, fallback string) string {
	var v string
	err := s.DB.QueryRow(`SELECT value FROM system_settings WHERE key = ?`, key).Scan(&v)
	if err != nil {
		return fallback
	}
	return v
}

func (s *Store) SetSetting(key, value string) error {
	now := time.Now().UnixMilli()
	_, err := s.DB.Exec(
		`INSERT INTO system_settings(key, value, updated_at) VALUES(?, ?, ?)
		 ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at`,
		key, value, now,
	)
	return err
}

func (s *Store) WriteAudit(adminID, action, targetUserID string, detail any, ip string) {
	b, _ := json.Marshal(detail)
	_, _ = s.DB.Exec(
		`INSERT INTO admin_audit_logs(admin_id, action, target_user_id, detail_json, ip, created_at)
		 VALUES(?, ?, ?, ?, ?, ?)`,
		adminID, action, targetUserID, string(b), ip, time.Now().UnixMilli(),
	)
}

// SnapshotDB creates a consistent SQLite backup copy via VACUUM INTO.
func (s *Store) SnapshotDB(destPath string) error {
	_ = os.Remove(destPath)
	if err := os.MkdirAll(filepath.Dir(destPath), 0o755); err != nil {
		return err
	}
	_, err := s.DB.Exec(`VACUUM INTO ?`, destPath)
	return err
}
