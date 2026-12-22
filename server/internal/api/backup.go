package api

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/rand"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"globalmeow-server/internal/crypto"
	"globalmeow-server/internal/security"
)

const backupMagic = "GMBAK1\n"
const backupSaltLen = 16

// handleAdminExportBackup exports all users, sync records, subscriptions, friendships, and avatars
// into a single Argon2id + AES-256-GCM encrypted `.gmbak` archive for safe server migration.
func (s *Server) handleAdminExportBackup(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Passphrase string `json:"passphrase"`
	}
	_ = readJSON(r, 4*1024, &body)
	pass := strings.TrimSpace(body.Passphrase)
	if pass == "" {
		pass = s.Cfg.BackupPassphrase
	}
	if len(pass) < 8 {
		writeErr(w, http.StatusBadRequest, "WEAK_PASSPHRASE", "请设置至少 8 位的备份加密口令（迁移恢复时必须使用该口令）")
		return
	}

	tmpDB := filepath.Join(os.TempDir(), fmt.Sprintf("gm-snapshot-%d.db", time.Now().UnixNano()))
	defer os.Remove(tmpDB)
	if err := s.Store.SnapshotDB(tmpDB); err != nil {
		writeErr(w, http.StatusInternalServerError, "SNAPSHOT_ERROR", "创建数据库快照失败："+err.Error())
		return
	}
	dbBytes, err := os.ReadFile(tmpDB)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "READ_ERROR", "读取快照失败")
		return
	}

	var userCount, syncCount int
	_ = s.Store.DB.QueryRow(`SELECT COUNT(*) FROM users`).Scan(&userCount)
	_ = s.Store.DB.QueryRow(`SELECT COUNT(*) FROM sync_records`).Scan(&syncCount)

	var tarBuf bytes.Buffer
	gw := gzip.NewWriter(&tarBuf)
	tw := tar.NewWriter(gw)

	addFile := func(name string, data []byte) error {
		hdr := &tar.Header{
			Name:    name,
			Mode:    0o600,
			Size:    int64(len(data)),
			ModTime: time.Now(),
		}
		if err := tw.WriteHeader(hdr); err != nil {
			return err
		}
		_, err := tw.Write(data)
		return err
	}

	manifest, _ := json.MarshalIndent(map[string]any{
		"format":       "GMBAK1",
		"version":      readCurrentServerVersion(),
		"exportedAt":   time.Now().UTC().Format(time.RFC3339),
		"userCount":    userCount,
		"syncRecords":  syncCount,
		"cipher":       "AES-256-GCM",
		"kdf":          "Argon2id(t=3,m=64MB,p=2)",
	}, "", "  ")
	if err := addFile("manifest.json", manifest); err != nil {
		writeErr(w, http.StatusInternalServerError, "PACK_ERROR", "打包清单失败")
		return
	}
	if err := addFile("globalmeow-server.db", dbBytes); err != nil {
		writeErr(w, http.StatusInternalServerError, "PACK_ERROR", "打包数据库失败")
		return
	}

	entries, _ := os.ReadDir(s.Cfg.AvatarDir)
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		data, err := os.ReadFile(filepath.Join(s.Cfg.AvatarDir, e.Name()))
		if err != nil {
			continue
		}
		_ = addFile("avatars/"+e.Name(), data)
	}
	_ = tw.Close()
	_ = gw.Close()

	salt := make([]byte, backupSaltLen)
	if _, err := io.ReadFull(rand.Reader, salt); err != nil {
		writeErr(w, http.StatusInternalServerError, "CRYPTO_ERROR", "生成随机盐失败")
		return
	}
	key := crypto.DeriveKeyArgon2id(pass, salt)
	sealed, err := crypto.EncryptBytesWithKey(tarBuf.Bytes(), key)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "CRYPTO_ERROR", "加密备份失败")
		return
	}

	s.Store.WriteAudit(currentUserID(r), "backup_export", "", map[string]any{
		"users":       userCount,
		"syncRecords": syncCount,
	}, security.ClientIP(r))

	filename := fmt.Sprintf("globalmeow-backup-%s.gmbak", time.Now().UTC().Format("20060102-150405"))
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("Content-Disposition", `attachment; filename="`+filename+`"`)
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(backupMagic))
	_, _ = w.Write(salt)
	_, _ = w.Write(sealed)
}

// handleAdminRestoreBackup decrypts an uploaded `.gmbak` archive, restores DB + avatars atomically.
func (s *Server) handleAdminRestoreBackup(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 200*1024*1024)
	if err := r.ParseMultipartForm(32 * 1024 * 1024); err != nil {
		writeErr(w, http.StatusBadRequest, "FILE_TOO_LARGE", "备份包过大或表单格式错误")
		return
	}
	pass := strings.TrimSpace(r.FormValue("passphrase"))
	if pass == "" {
		pass = s.Cfg.BackupPassphrase
	}
	if len(pass) < 8 {
		writeErr(w, http.StatusBadRequest, "WEAK_PASSPHRASE", "请输入导出时使用的备份加密口令")
		return
	}
	file, _, err := r.FormFile("backup")
	if err != nil {
		writeErr(w, http.StatusBadRequest, "MISSING_FILE", "请上传 backup (.gmbak) 文件")
		return
	}
	defer file.Close()

	raw, err := io.ReadAll(file)
	if err != nil || len(raw) < len(backupMagic)+backupSaltLen+16 {
		writeErr(w, http.StatusBadRequest, "INVALID_BACKUP", "备份文件格式无效")
		return
	}
	if string(raw[:len(backupMagic)]) != backupMagic {
		writeErr(w, http.StatusBadRequest, "INVALID_MAGIC", "不是有效的 GlobalMeow 加密备份文件 (.gmbak)")
		return
	}
	salt := raw[len(backupMagic) : len(backupMagic)+backupSaltLen]
	sealed := raw[len(backupMagic)+backupSaltLen:]
	key := crypto.DeriveKeyArgon2id(pass, salt)
	plainGz, err := crypto.DecryptBytesWithKey(sealed, key)
	if err != nil {
		writeErr(w, http.StatusForbidden, "DECRYPT_FAILED", "解密失败：口令错误或备份文件已被篡改")
		return
	}

	gr, err := gzip.NewReader(bytes.NewReader(plainGz))
	if err != nil {
		writeErr(w, http.StatusBadRequest, "CORRUPT_ARCHIVE", "备份解压失败")
		return
	}
	defer gr.Close()
	tr := tar.NewReader(gr)

	tmpDir, err := os.MkdirTemp("", "gm-restore-*")
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "TEMP_ERROR", "创建临时目录失败")
		return
	}
	defer os.RemoveAll(tmpDir)

	var restoredDB string
	avatarCount := 0
	for {
		hdr, err := tr.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			writeErr(w, http.StatusBadRequest, "CORRUPT_TAR", "读取归档条目失败")
			return
		}
		clean := filepath.Clean(hdr.Name)
		if strings.HasPrefix(clean, "..") {
			continue
		}
		if clean == "globalmeow-server.db" {
			data, err := io.ReadAll(tr)
			if err != nil {
				writeErr(w, http.StatusInternalServerError, "READ_ERROR", "读取备份数据库失败")
				return
			}
			restoredDB = filepath.Join(tmpDir, "globalmeow-server.db")
			if err := os.WriteFile(restoredDB, data, 0o600); err != nil {
				writeErr(w, http.StatusInternalServerError, "WRITE_ERROR", "写入临时数据库失败")
				return
			}
		} else if strings.HasPrefix(clean, "avatars/") {
			name := filepath.Base(clean)
			if name == "" || name == "." || name == "/" {
				continue
			}
			data, err := io.ReadAll(tr)
			if err != nil {
				continue
			}
			_ = os.MkdirAll(filepath.Join(tmpDir, "avatars"), 0o755)
			if os.WriteFile(filepath.Join(tmpDir, "avatars", name), data, 0o644) == nil {
				avatarCount++
			}
		}
	}

	if restoredDB == "" {
		writeErr(w, http.StatusBadRequest, "MISSING_DB", "备份包中缺少数据库文件")
		return
	}

	// Copy restored avatars into live avatar dir
	_ = os.MkdirAll(s.Cfg.AvatarDir, 0o755)
	if entries, err := os.ReadDir(filepath.Join(tmpDir, "avatars")); err == nil {
		for _, e := range entries {
			if e.IsDir() {
				continue
			}
			if data, err := os.ReadFile(filepath.Join(tmpDir, "avatars", e.Name())); err == nil {
				_ = os.WriteFile(filepath.Join(s.Cfg.AvatarDir, e.Name()), data, 0o644)
			}
		}
	}

	// Atomically replace DB file (operator should restart container after restore to reopen WAL cleanly)
	if data, err := os.ReadFile(restoredDB); err == nil {
		tmpTarget := s.Cfg.DBPath + ".restored"
		if err := os.WriteFile(tmpTarget, data, 0o600); err != nil {
			writeErr(w, http.StatusInternalServerError, "WRITE_ERROR", "保存恢复数据库失败")
			return
		}
		_ = os.Remove(s.Cfg.DBPath + "-wal")
		_ = os.Remove(s.Cfg.DBPath + "-shm")
		if err := os.Rename(tmpTarget, s.Cfg.DBPath); err != nil {
			writeErr(w, http.StatusInternalServerError, "RENAME_ERROR", "替换数据库失败："+err.Error())
			return
		}
	}

	s.Store.WriteAudit(currentUserID(r), "backup_restore", "", map[string]any{"avatars": avatarCount}, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":      true,
		"avatars": avatarCount,
		"message": "备份解密并恢复成功！请执行 docker compose restart globalmeow-server 完成数据库重载。",
	})
}
