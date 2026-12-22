package api

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"globalmeow-server/internal/config"
	"globalmeow-server/internal/crypto"
	"globalmeow-server/internal/mail"
	"globalmeow-server/internal/media"
	"globalmeow-server/internal/security"
)

func (s *Server) handleAdminOverview(w http.ResponseWriter, r *http.Request) {
	var totalUsers, bannedUsers, vipUsers, syncRecords int
	_ = s.Store.DB.QueryRow(`SELECT COUNT(*) FROM users WHERE role != 'admin'`).Scan(&totalUsers)
	_ = s.Store.DB.QueryRow(`SELECT COUNT(*) FROM users WHERE role != 'admin' AND status != 'active'`).Scan(&bannedUsers)
	now := time.Now().UnixMilli()
	_ = s.Store.DB.QueryRow(
		`SELECT COUNT(*) FROM subscriptions sub
		 JOIN users u ON u.id = sub.user_id
		 WHERE u.role != 'admin' AND sub.status = 'active' AND sub.plan_code != 'free'
		   AND (sub.plan_code = 'lifetime' OR sub.expires_at IS NULL OR sub.expires_at > ?)`,
		now,
	).Scan(&vipUsers)
	_ = s.Store.DB.QueryRow(`SELECT COUNT(*) FROM sync_records`).Scan(&syncRecords)

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":          true,
		"version":     readCurrentServerVersion(),
		"totalUsers":  totalUsers,
		"bannedUsers": bannedUsers,
		"vipUsers":    vipUsers,
		"syncRecords": syncRecords,
	})
}

func (s *Server) handleAdminListUsers(w http.ResponseWriter, r *http.Request) {
	q := strings.TrimSpace(r.URL.Query().Get("q"))
	filter := strings.TrimSpace(r.URL.Query().Get("filter")) // all | banned | vip

	query := `SELECT id, email, nickname, bio, avatar_file, role, status, ban_reason, created_at, last_login_at
	          FROM users WHERE role != 'admin'`
	args := []any{}
	if q != "" {
		like := "%" + q + "%"
		query += ` AND (email LIKE ? OR nickname LIKE ? OR id LIKE ?)`
		args = append(args, like, like, like)
	}
	if filter == "banned" {
		query += ` AND status != 'active'`
	}
	query += ` ORDER BY created_at DESC LIMIT 200`

	rows, err := s.Store.DB.Query(query, args...)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "查询用户失败")
		return
	}

	type rawUser struct {
		id, email, nick, bio, av, role, status, banReason string
		createdAt                                         int64
		lastLogin                                         sqlNullInt64
	}
	rawUsers := make([]rawUser, 0)
	for rows.Next() {
		var u rawUser
		if err := rows.Scan(&u.id, &u.email, &u.nick, &u.bio, &u.av, &u.role, &u.status, &u.banReason, &u.createdAt, &u.lastLogin); err != nil {
			continue
		}
		rawUsers = append(rawUsers, u)
	}
	_ = rows.Close()

	items := make([]map[string]any, 0, len(rawUsers))
	for _, u := range rawUsers {
		sub := s.loadUserSubscription(u.id)
		if filter == "vip" && sub["isVip"] != true {
			continue
		}
		avURL := ""
		if u.av != "" {
			avURL = "/api/v1/avatars/" + u.av
		}
		var ll any
		if u.lastLogin.Valid {
			ll = u.lastLogin.Int64
		}
		items = append(items, map[string]any{
			"id":           u.id,
			"email":        u.email,
			"nickname":     u.nick,
			"bio":          u.bio,
			"avatarUrl":    avURL,
			"role":         u.role,
			"status":       u.status,
			"banReason":    u.banReason,
			"createdAt":    u.createdAt,
			"lastLoginAt":  ll,
			"subscription": sub,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "users": items})
}

func (s *Server) handleAdminSetSubscription(w http.ResponseWriter, r *http.Request) {
	uid := r.PathValue("id")
	var body struct {
		PlanCode string `json:"planCode"` // vip_monthly | vip_yearly | lifetime | custom
		Days     int    `json:"days"`
		Note     string `json:"note"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "参数错误")
		return
	}
	plan := strings.TrimSpace(body.PlanCode)
	if plan == "" {
		plan = "vip_monthly"
	}
	now := time.Now()
	var expiresAt any
	switch plan {
	case "lifetime":
		expiresAt = nil
	case "vip_yearly":
		days := body.Days
		if days <= 0 {
			days = 365
		}
		expiresAt = now.AddDate(0, 0, days).UnixMilli()
	case "vip_monthly":
		days := body.Days
		if days <= 0 {
			days = 30
		}
		expiresAt = now.AddDate(0, 0, days).UnixMilli()
	default:
		days := body.Days
		if days <= 0 {
			days = 30
		}
		expiresAt = now.AddDate(0, 0, days).UnixMilli()
	}

	adminID := currentUserID(r)
	_, err := s.Store.DB.Exec(
		`INSERT INTO subscriptions(id, user_id, plan_code, status, starts_at, expires_at, source, note, updated_by, updated_at)
		 VALUES(?, ?, ?, 'active', ?, ?, 'admin_grant', ?, ?, ?)
		 ON CONFLICT(user_id) DO UPDATE SET
		   plan_code = excluded.plan_code,
		   status = 'active',
		   starts_at = excluded.starts_at,
		   expires_at = excluded.expires_at,
		   source = 'admin_grant',
		   note = excluded.note,
		   updated_by = excluded.updated_by,
		   updated_at = excluded.updated_at`,
		"sub_"+uuid.NewString(), uid, plan, now.UnixMilli(), expiresAt, strings.TrimSpace(body.Note), adminID, now.UnixMilli(),
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "更新订阅失败")
		return
	}
	s.Store.WriteAudit(adminID, "subscription_grant", uid, body, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "subscription": s.loadUserSubscription(uid)})
}

func (s *Server) handleAdminDeleteSubscription(w http.ResponseWriter, r *http.Request) {
	uid := r.PathValue("id")
	_, _ = s.Store.DB.Exec(`DELETE FROM subscriptions WHERE user_id = ?`, uid)
	s.Store.WriteAudit(currentUserID(r), "subscription_delete", uid, map[string]any{}, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleAdminBanUser(w http.ResponseWriter, r *http.Request) {
	uid := r.PathValue("id")
	if uid == currentUserID(r) {
		writeErr(w, http.StatusBadRequest, "SELF_BAN", "不能封禁当前管理员自己")
		return
	}
	var body struct {
		Banned bool   `json:"banned"`
		Reason string `json:"reason"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "参数错误")
		return
	}
	status := "active"
	reason := ""
	if body.Banned {
		status = "banned"
		reason = strings.TrimSpace(body.Reason)
		_, _ = s.Store.DB.Exec(`UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ?`, time.Now().UnixMilli(), uid)
	}
	_, _ = s.Store.DB.Exec(`UPDATE users SET status = ?, ban_reason = ? WHERE id = ?`, status, reason, uid)
	action := "user_unban"
	if body.Banned {
		action = "user_ban"
	}
	s.Store.WriteAudit(currentUserID(r), action, uid, body, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "status": status})
}

func (s *Server) handleAdminDeleteUser(w http.ResponseWriter, r *http.Request) {
	uid := r.PathValue("id")
	if uid == currentUserID(r) {
		writeErr(w, http.StatusBadRequest, "SELF_DELETE", "不能删除当前管理员自己")
		return
	}
	var avatarFile, email string
	if err := s.Store.DB.QueryRow(`SELECT avatar_file, email FROM users WHERE id = ?`, uid).Scan(&avatarFile, &email); err != nil {
		writeErr(w, http.StatusNotFound, "USER_NOT_FOUND", "用户不存在")
		return
	}
	_, err := s.Store.DB.Exec(`DELETE FROM users WHERE id = ?`, uid)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "删除用户失败")
		return
	}
	media.DeleteAvatarFile(s.Cfg.AvatarDir, avatarFile)
	s.Store.WriteAudit(currentUserID(r), "user_delete", uid, map[string]any{"email": email}, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleAdminGetSettings(w http.ResponseWriter, r *http.Request) {
	primary, fallback := s.effectiveSMTP()
	primary.Pass = ""
	fallback.Pass = ""
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":                  true,
		"regEnabled":          s.regEnabled(),
		"regIpDailyLimit":     s.regIPDailyLimit(),
		"blockedEmailDomains": s.Store.GetSetting("blocked_email_domains", ""),
		"smtpPresets":         config.SMTPPresets,
		"smtpPrimary":         primary,
		"smtpFallback":        fallback,
	})
}

func (s *Server) handleAdminUpdateSettings(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RegEnabled          *bool              `json:"regEnabled"`
		RegIPDailyLimit     *int               `json:"regIpDailyLimit"`
		BlockedEmailDomains *string            `json:"blockedEmailDomains"`
		SMTPPrimary         *config.SMTPConfig `json:"smtpPrimary"`
		SMTPFallback        *config.SMTPConfig `json:"smtpFallback"`
	}
	if err := readJSON(r, 16*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "参数错误")
		return
	}
	if body.RegEnabled != nil {
		v := "false"
		if *body.RegEnabled {
			v = "true"
		}
		_ = s.Store.SetSetting("reg_enabled", v)
	}
	if body.RegIPDailyLimit != nil && *body.RegIPDailyLimit > 0 {
		_ = s.Store.SetSetting("reg_ip_daily_limit", strconv.Itoa(*body.RegIPDailyLimit))
	}
	if body.BlockedEmailDomains != nil {
		_ = s.Store.SetSetting("blocked_email_domains", strings.TrimSpace(*body.BlockedEmailDomains))
	}
	if body.SMTPPrimary != nil {
		p := config.ResolveSMTPPreset(*body.SMTPPrimary)
		_ = s.Store.SetSetting("smtp_primary_provider", p.Provider)
		_ = s.Store.SetSetting("smtp_primary_host", p.Host)
		_ = s.Store.SetSetting("smtp_primary_port", strconv.Itoa(p.Port))
		_ = s.Store.SetSetting("smtp_primary_user", p.User)
		_ = s.Store.SetSetting("smtp_primary_from", p.From)
		_ = s.Store.SetSetting("smtp_primary_tls", p.TLS)
		if strings.TrimSpace(p.Pass) != "" {
			if enc, err := crypto.EncryptString(p.Pass, s.Cfg.MasterKey); err == nil {
				_ = s.Store.SetSetting("smtp_primary_pass", enc)
			}
		}
	}
	if body.SMTPFallback != nil {
		fb := config.ResolveSMTPPreset(*body.SMTPFallback)
		_ = s.Store.SetSetting("smtp_fallback_provider", fb.Provider)
		_ = s.Store.SetSetting("smtp_fallback_host", fb.Host)
		_ = s.Store.SetSetting("smtp_fallback_port", strconv.Itoa(fb.Port))
		_ = s.Store.SetSetting("smtp_fallback_user", fb.User)
		_ = s.Store.SetSetting("smtp_fallback_from", fb.From)
		_ = s.Store.SetSetting("smtp_fallback_tls", fb.TLS)
		if strings.TrimSpace(fb.Pass) != "" {
			if enc, err := crypto.EncryptString(fb.Pass, s.Cfg.MasterKey); err == nil {
				_ = s.Store.SetSetting("smtp_fallback_pass", enc)
			}
		}
	}
	s.Store.WriteAudit(currentUserID(r), "settings_update", "", map[string]any{}, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleAdminTestSMTP(w http.ResponseWriter, r *http.Request) {
	var body struct {
		To string `json:"to"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil || !strings.Contains(body.To, "@") {
		writeErr(w, http.StatusBadRequest, "INVALID_EMAIL", "请输入有效收件邮箱")
		return
	}
	primary, fallback := s.effectiveSMTP()
	used, err := mail.SendWithFallback(
		primary,
		fallback,
		strings.TrimSpace(body.To),
		"【歪果喵】SMTP 测试邮件",
		"<p>恭喜，你的 GlobalMeow 服务端 SMTP 发信配置工作正常！</p>",
	)
	if err != nil {
		writeErr(w, http.StatusBadGateway, "SMTP_FAILED", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "provider": used})
}

func (s *Server) handleAdminAuditLogs(w http.ResponseWriter, r *http.Request) {
	rows, err := s.Store.DB.Query(
		`SELECT id, admin_id, action, target_user_id, detail_json, ip, created_at
		 FROM admin_audit_logs ORDER BY created_at DESC LIMIT 100`,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "查询审计日志失败")
		return
	}
	defer rows.Close()

	logs := make([]map[string]any, 0)
	for rows.Next() {
		var id, createdAt int64
		var adminID, action, target, detail, ip string
		if err := rows.Scan(&id, &adminID, &action, &target, &detail, &ip, &createdAt); err != nil {
			continue
		}
		logs = append(logs, map[string]any{
			"id":           id,
			"adminId":      adminID,
			"action":       action,
			"targetUserId": target,
			"detail":       detail,
			"ip":           ip,
			"createdAt":    createdAt,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "logs": logs})
}
