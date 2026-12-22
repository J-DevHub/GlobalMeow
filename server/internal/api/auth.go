package api

import (
	"crypto/rand"
	"fmt"
	"math/big"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"globalmeow-server/internal/config"
	"globalmeow-server/internal/crypto"
	"globalmeow-server/internal/mail"
	"globalmeow-server/internal/security"
)

func (s *Server) effectiveSMTP() (config.SMTPConfig, config.SMTPConfig) {
	p := s.Cfg.SMTPPrimary
	if raw := s.Store.GetSetting("smtp_primary_provider", ""); raw != "" {
		p.Provider = raw
		p.Host = s.Store.GetSetting("smtp_primary_host", p.Host)
		if port, err := strconv.Atoi(s.Store.GetSetting("smtp_primary_port", "0")); err == nil && port > 0 {
			p.Port = port
		}
		p.User = s.Store.GetSetting("smtp_primary_user", p.User)
		if encPass := s.Store.GetSetting("smtp_primary_pass", ""); encPass != "" {
			if dec, err := crypto.DecryptString(encPass, s.Cfg.MasterKey); err == nil {
				p.Pass = dec
			}
		}
		p.From = s.Store.GetSetting("smtp_primary_from", p.From)
		p.TLS = s.Store.GetSetting("smtp_primary_tls", p.TLS)
	}
	fb := s.Cfg.SMTPFallback
	if raw := s.Store.GetSetting("smtp_fallback_provider", ""); raw != "" {
		fb.Provider = raw
		fb.Host = s.Store.GetSetting("smtp_fallback_host", fb.Host)
		if port, err := strconv.Atoi(s.Store.GetSetting("smtp_fallback_port", "0")); err == nil && port > 0 {
			fb.Port = port
		}
		fb.User = s.Store.GetSetting("smtp_fallback_user", fb.User)
		if encPass := s.Store.GetSetting("smtp_fallback_pass", ""); encPass != "" {
			if dec, err := crypto.DecryptString(encPass, s.Cfg.MasterKey); err == nil {
				fb.Pass = dec
			}
		}
		fb.From = s.Store.GetSetting("smtp_fallback_from", fb.From)
		fb.TLS = s.Store.GetSetting("smtp_fallback_tls", fb.TLS)
	}
	return config.ResolveSMTPPreset(p), config.ResolveSMTPPreset(fb)
}

func (s *Server) regEnabled() bool {
	def := "false"
	if s.Cfg.RegEnabled {
		def = "true"
	}
	return s.Store.GetSetting("reg_enabled", def) == "true"
}

func (s *Server) regIPDailyLimit() int {
	v := s.Store.GetSetting("reg_ip_daily_limit", strconv.Itoa(s.Cfg.RegIPDailyLimit))
	if n, err := strconv.Atoi(v); err == nil && n > 0 {
		return n
	}
	return 3
}

func (s *Server) blockedDomains() []string {
	raw := s.Store.GetSetting("blocked_email_domains", "")
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	return strings.Split(raw, ",")
}

func generate6DigitCode() string {
	n, err := rand.Int(rand.Reader, big.NewInt(1000000))
	if err != nil {
		return "123456"
	}
	return fmt.Sprintf("%06d", n.Int64())
}

func (s *Server) handleSendEmailCode(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Email          string `json:"email"`
		Purpose        string `json:"purpose"` // register | reset_password
		TurnstileToken string `json:"turnstileToken"`
	}
	if err := readJSON(r, 8*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "请求参数格式错误")
		return
	}
	ip := security.ClientIP(r)
	if !security.VerifyTurnstile(s.Cfg.TurnstileSecret, body.TurnstileToken, ip) {
		writeErr(w, http.StatusForbidden, "CAPTCHA_FAILED", "人机验证未通过")
		return
	}

	purpose := strings.TrimSpace(body.Purpose)
	if purpose != "register" && purpose != "reset_password" {
		purpose = "register"
	}
	email := security.NormalizeEmail(body.Email)
	if !strings.Contains(email, "@") || !strings.Contains(email, ".") {
		writeErr(w, http.StatusBadRequest, "INVALID_EMAIL", "邮箱格式不正确")
		return
	}
	if purpose == "register" {
		if !s.regEnabled() {
			writeErr(w, http.StatusForbidden, "REG_DISABLED", "管理员已暂停新用户注册")
			return
		}
		if security.IsDisposableEmail(email, s.blockedDomains()) {
			writeErr(w, http.StatusForbidden, "DISPOSABLE_EMAIL", "不支持使用临时/一次性邮箱注册")
			return
		}
		var exists int
		_ = s.Store.DB.QueryRow(`SELECT COUNT(*) FROM users WHERE email = ?`, email).Scan(&exists)
		if exists > 0 {
			writeErr(w, http.StatusConflict, "EMAIL_EXISTS", "该邮箱已注册")
			return
		}
	}

	if !s.Limiter.Allow("mail_cd:"+email, 1, 60*time.Second) {
		writeErr(w, http.StatusTooManyRequests, "COOLDOWN", "发送过于频繁，请 60 秒后再试")
		return
	}
	if !s.Limiter.Allow("mail_day:"+email, 5, 24*time.Hour) || !s.Limiter.Allow("mail_ip:"+ip, 10, time.Hour) {
		writeErr(w, http.StatusTooManyRequests, "RATE_LIMIT", "今日验证码发送次数已达上限")
		return
	}

	code := generate6DigitCode()
	now := time.Now()
	_, err := s.Store.DB.Exec(
		`INSERT INTO email_verifications(email, purpose, code_hash, expires_at, created_ip, created_at)
		 VALUES(?, ?, ?, ?, ?, ?)`,
		email, purpose, crypto.SHA256Hex(code), now.Add(10*time.Minute).UnixMilli(), ip, now.UnixMilli(),
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "生成验证码失败")
		return
	}

	subject := "【歪果喵】邮箱验证码"
	html := fmt.Sprintf(
		`<div style="font-family:sans-serif;max-width:480px;margin:0 auto;padding:24px;border:1px solid #eee;border-radius:12px;">
		  <h2 style="margin:0 0 12px;">歪果喵 GlobalMeow</h2>
		  <p>你的验证码是：</p>
		  <p style="font-size:28px;font-weight:800;letter-spacing:6px;color:#4f46e5;">%s</p>
		  <p style="color:#666;font-size:13px;">有效期 10 分钟，请勿泄露给他人。</p>
		</div>`,
		code,
	)
	primary, fallback := s.effectiveSMTP()
	provider, err := mail.SendWithFallback(primary, fallback, email, subject, html)
	if err != nil {
		writeErr(w, http.StatusBadGateway, "SMTP_FAILED", "验证码发送失败："+err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":       true,
		"provider": provider,
		"message":  "验证码已发送，请查收邮箱（注意垃圾箱）",
	})
}

func (s *Server) verifyAndConsumeCode(email, purpose, code string) bool {
	var id int64
	var codeHash string
	var attempts int
	var expiresAt int64
	err := s.Store.DB.QueryRow(
		`SELECT id, code_hash, attempts, expires_at FROM email_verifications
		 WHERE email = ? AND purpose = ? AND used_at IS NULL
		 ORDER BY created_at DESC LIMIT 1`,
		email, purpose,
	).Scan(&id, &codeHash, &attempts, &expiresAt)
	if err != nil {
		return false
	}
	if time.Now().UnixMilli() > expiresAt || attempts >= 5 {
		return false
	}
	if crypto.SHA256Hex(strings.TrimSpace(code)) != codeHash {
		_, _ = s.Store.DB.Exec(`UPDATE email_verifications SET attempts = attempts + 1 WHERE id = ?`, id)
		return false
	}
	_, _ = s.Store.DB.Exec(`UPDATE email_verifications SET used_at = ? WHERE id = ?`, time.Now().UnixMilli(), id)
	return true
}

func (s *Server) handleRegister(w http.ResponseWriter, r *http.Request) {
	if !s.regEnabled() {
		writeErr(w, http.StatusForbidden, "REG_DISABLED", "管理员已暂停新用户注册")
		return
	}
	var body struct {
		Email      string `json:"email"`
		Password   string `json:"password"`
		Code       string `json:"code"`
		Nickname   string `json:"nickname"`
		DeviceID   string `json:"deviceId"`
		DeviceName string `json:"deviceName"`
	}
	if err := readJSON(r, 8*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "请求参数格式错误")
		return
	}
	ip := security.ClientIP(r)
	if !s.Limiter.Allow("reg_ip:"+ip, s.regIPDailyLimit(), 24*time.Hour) {
		writeErr(w, http.StatusTooManyRequests, "REG_LIMIT", "当前网络今日注册账号数已达上限")
		return
	}
	email := security.NormalizeEmail(body.Email)
	if len(body.Password) < 6 {
		writeErr(w, http.StatusBadRequest, "WEAK_PASSWORD", "密码长度至少 6 位")
		return
	}
	if security.IsDisposableEmail(email, s.blockedDomains()) {
		writeErr(w, http.StatusForbidden, "DISPOSABLE_EMAIL", "不支持使用临时/一次性邮箱注册")
		return
	}
	if !s.verifyAndConsumeCode(email, "register", body.Code) {
		writeErr(w, http.StatusBadRequest, "CODE_INVALID", "验证码无效或已过期")
		return
	}
	hash, err := crypto.HashPassword(body.Password)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "HASH_ERROR", "密码加密失败")
		return
	}
	nickname := strings.TrimSpace(body.Nickname)
	if nickname == "" {
		nickname = strings.Split(email, "@")[0]
	}
	uid := "u_" + uuid.NewString()
	now := time.Now().UnixMilli()
	_, err = s.Store.DB.Exec(
		`INSERT INTO users(id, email, password_hash, nickname, role, status, email_verified_at, leaderboard_visible, created_at, last_login_at)
		 VALUES(?, ?, ?, ?, 'user', 'active', ?, 1, ?, ?)`,
		uid, email, hash, nickname, now, now, now,
	)
	if err != nil {
		writeErr(w, http.StatusConflict, "EMAIL_EXISTS", "该邮箱已被注册")
		return
	}
	s.issueSessionResponse(w, uid, "user", body.DeviceID, body.DeviceName)
}

func (s *Server) handleLogin(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Email      string `json:"email"`
		Password   string `json:"password"`
		DeviceID   string `json:"deviceId"`
		DeviceName string `json:"deviceName"`
	}
	if err := readJSON(r, 8*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "请求参数格式错误")
		return
	}
	ip := security.ClientIP(r)
	email := security.NormalizeEmail(body.Email)
	if !s.Limiter.Allow("login_ip:"+ip+":"+email, 10, 15*time.Minute) {
		writeErr(w, http.StatusTooManyRequests, "LOGIN_LOCKED", "登录尝试过多，请 15 分钟后再试")
		return
	}

	var uid, hash, role, status, banReason string
	err := s.Store.DB.QueryRow(
		`SELECT id, password_hash, role, status, ban_reason FROM users WHERE email = ?`, email,
	).Scan(&uid, &hash, &role, &status, &banReason)
	if err != nil || !crypto.VerifyPassword(body.Password, hash) {
		writeErr(w, http.StatusUnauthorized, "INVALID_CREDENTIALS", "邮箱或密码错误")
		return
	}
	if status != "active" {
		msg := "账号已被封禁"
		if banReason != "" {
			msg += "：" + banReason
		}
		writeErr(w, http.StatusForbidden, "USER_BANNED", msg)
		return
	}
	_, _ = s.Store.DB.Exec(`UPDATE users SET last_login_at = ? WHERE id = ?`, time.Now().UnixMilli(), uid)
	s.issueSessionResponse(w, uid, role, body.DeviceID, body.DeviceName)
}

func (s *Server) issueSessionResponse(w http.ResponseWriter, uid, role, deviceID, deviceName string) {
	access, err := s.signAccessToken(uid, role)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "TOKEN_ERROR", "签发令牌失败")
		return
	}
	refreshRaw := randomHex(32)
	now := time.Now()
	_, _ = s.Store.DB.Exec(
		`INSERT INTO refresh_tokens(id, user_id, device_id, device_name, token_hash, expires_at, created_at)
		 VALUES(?, ?, ?, ?, ?, ?, ?)`,
		"rt_"+uuid.NewString(), uid, deviceID, deviceName,
		crypto.SHA256Hex(refreshRaw), now.Add(30*24*time.Hour).UnixMilli(), now.UnixMilli(),
	)
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":           true,
		"accessToken":  access,
		"refreshToken": refreshRaw,
		"user":         s.loadUserProfile(uid),
	})
}

func (s *Server) handleRefresh(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RefreshToken string `json:"refreshToken"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil || strings.TrimSpace(body.RefreshToken) == "" {
		writeErr(w, http.StatusBadRequest, "BAD_REQUEST", "缺少 refreshToken")
		return
	}
	var uid string
	var expiresAt int64
	var revoked sqlNullInt64
	err := s.Store.DB.QueryRow(
		`SELECT user_id, expires_at, revoked_at FROM refresh_tokens WHERE token_hash = ?`,
		crypto.SHA256Hex(body.RefreshToken),
	).Scan(&uid, &expiresAt, &revoked)
	if err != nil || revoked.Valid || time.Now().UnixMilli() > expiresAt {
		writeErr(w, http.StatusUnauthorized, "REFRESH_INVALID", "登录状态已失效，请重新登录")
		return
	}
	var role, status string
	if err := s.Store.DB.QueryRow(`SELECT role, status FROM users WHERE id = ?`, uid).Scan(&role, &status); err != nil || status != "active" {
		writeErr(w, http.StatusForbidden, "USER_BANNED", "账号不可用")
		return
	}
	access, err := s.signAccessToken(uid, role)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "TOKEN_ERROR", "签发令牌失败")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":          true,
		"accessToken": access,
		"user":        s.loadUserProfile(uid),
	})
}

func (s *Server) handleLogout(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RefreshToken string `json:"refreshToken"`
	}
	_ = readJSON(r, 4*1024, &body)
	if strings.TrimSpace(body.RefreshToken) != "" {
		_, _ = s.Store.DB.Exec(
			`UPDATE refresh_tokens SET revoked_at = ? WHERE token_hash = ? AND user_id = ?`,
			time.Now().UnixMilli(), crypto.SHA256Hex(body.RefreshToken), currentUserID(r),
		)
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleResetPassword(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Email       string `json:"email"`
		Code        string `json:"code"`
		NewPassword string `json:"newPassword"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "请求参数格式错误")
		return
	}
	email := security.NormalizeEmail(body.Email)
	if len(body.NewPassword) < 6 {
		writeErr(w, http.StatusBadRequest, "WEAK_PASSWORD", "新密码至少 6 位")
		return
	}
	if !s.verifyAndConsumeCode(email, "reset_password", body.Code) {
		writeErr(w, http.StatusBadRequest, "CODE_INVALID", "验证码无效或已过期")
		return
	}
	hash, err := crypto.HashPassword(body.NewPassword)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "HASH_ERROR", "密码加密失败")
		return
	}
	res, err := s.Store.DB.Exec(`UPDATE users SET password_hash = ? WHERE email = ?`, hash, email)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "更新密码失败")
		return
	}
	if rows, _ := res.RowsAffected(); rows == 0 {
		writeErr(w, http.StatusNotFound, "USER_NOT_FOUND", "账号不存在")
		return
	}
	// Revoke existing sessions after password reset
	_, _ = s.Store.DB.Exec(
		`UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = (SELECT id FROM users WHERE email = ?)`,
		time.Now().UnixMilli(), email,
	)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "message": "密码已重置，请重新登录"})
}

type sqlNullInt64 struct {
	Int64 int64
	Valid bool
}

func (n *sqlNullInt64) Scan(value any) error {
	if value == nil {
		n.Int64, n.Valid = 0, false
		return nil
	}
	if v, ok := value.(int64); ok {
		n.Int64, n.Valid = v, true
	}
	return nil
}
