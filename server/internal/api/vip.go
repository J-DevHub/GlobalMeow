package api

import (
	"crypto/rand"
	"database/sql"
	"math/big"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"

	"globalmeow-server/internal/security"
)

const keyAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" // excludes easily confused 0/O/1/I

func generateVipCode(prefix string) string {
	cleanPrefix := strings.ToUpper(strings.TrimSpace(prefix))
	if cleanPrefix == "" {
		cleanPrefix = "GM"
	}
	part := func(n int) string {
		b := make([]byte, n)
		for i := range b {
			idx, _ := rand.Int(rand.Reader, big.NewInt(int64(len(keyAlphabet))))
			b[i] = keyAlphabet[idx.Int64()]
		}
		return string(b)
	}
	return cleanPrefix + "-" + part(4) + "-" + part(4) + "-" + part(4)
}

func planCodeForDays(days int) string {
	switch {
	case days >= 36500:
		return "lifetime"
	case days >= 360:
		return "vip_yearly"
	case days >= 28:
		return "vip_monthly"
	default:
		return "vip_custom"
	}
}

// POST /api/v1/vip/redeem
func (s *Server) handleRedeemVip(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Code string `json:"code"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "请求参数格式错误")
		return
	}
	code := strings.ToUpper(strings.TrimSpace(body.Code))
	if code == "" {
		writeErr(w, http.StatusBadRequest, "EMPTY_CODE", "请输入 VIP 兑换卡密")
		return
	}

	uid := currentUserID(r)
	ip := security.ClientIP(r)
	if !s.Limiter.Allow("redeem:"+uid+":"+ip, 15, 10*time.Minute) {
		writeErr(w, http.StatusTooManyRequests, "RATE_LIMIT", "兑换尝试过于频繁，请稍后再试")
		return
	}

	tx, err := s.Store.DB.Begin()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "开启事务失败")
		return
	}
	defer tx.Rollback()

	var durationDays int
	var status string
	err = tx.QueryRow(`SELECT duration_days, status FROM vip_tokens WHERE code = ?`, code).Scan(&durationDays, &status)
	if err != nil || status != "unused" {
		writeErr(w, http.StatusBadRequest, "INVALID_TOKEN", "卡密无效、已被使用或已作废")
		return
	}

	nowMs := time.Now().UnixMilli()
	res, err := tx.Exec(
		`UPDATE vip_tokens SET status = 'used', used_by = ?, used_at = ? WHERE code = ? AND status = 'unused'`,
		uid, nowMs, code,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "核销卡密失败")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		writeErr(w, http.StatusBadRequest, "INVALID_TOKEN", "卡密已被使用")
		return
	}

	// Read existing subscription to stack remaining days
	var curPlan, curStatus string
	var curExp sql.NullInt64
	_ = tx.QueryRow(`SELECT plan_code, status, expires_at FROM subscriptions WHERE user_id = ?`, uid).Scan(&curPlan, &curStatus, &curExp)

	plan := planCodeForDays(durationDays)
	var newExp any
	if plan == "lifetime" || (curStatus == "active" && curPlan == "lifetime") {
		plan = "lifetime"
		newExp = nil
	} else {
		base := nowMs
		if curStatus == "active" && curExp.Valid && curExp.Int64 > nowMs {
			base = curExp.Int64
		}
		newExp = base + int64(durationDays)*24*3600*1000
	}

	_, err = tx.Exec(
		`INSERT INTO subscriptions(id, user_id, plan_code, status, starts_at, expires_at, source, note, updated_by, updated_at)
		 VALUES(?, ?, ?, 'active', ?, ?, 'redeem', ?, ?, ?)
		 ON CONFLICT(user_id) DO UPDATE SET
		   plan_code = excluded.plan_code,
		   status = 'active',
		   expires_at = excluded.expires_at,
		   source = 'redeem',
		   note = excluded.note,
		   updated_by = excluded.updated_by,
		   updated_at = excluded.updated_at`,
		"sub_"+uuid.NewString(), uid, plan, nowMs, newExp, "卡密兑换: "+code, uid, nowMs,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "更新 VIP 权益失败")
		return
	}

	if err := tx.Commit(); err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "提交兑换事务失败")
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":           true,
		"durationDays": durationDays,
		"user":         s.loadUserProfile(uid),
	})
}

// GET /api/v1/admin/vip/tokens
func (s *Server) handleAdminListVipTokens(w http.ResponseWriter, r *http.Request) {
	status := strings.TrimSpace(r.URL.Query().Get("status"))
	q := strings.ToUpper(strings.TrimSpace(r.URL.Query().Get("q")))

	query := `SELECT t.code, t.duration_days, t.status, t.batch_note, t.created_at, t.used_by, t.used_at,
	                 COALESCE(u.email, '')
	          FROM vip_tokens t
	          LEFT JOIN users u ON u.id = t.used_by
	          WHERE 1=1`
	args := []any{}
	if status != "" && status != "all" {
		query += ` AND t.status = ?`
		args = append(args, status)
	}
	if q != "" {
		like := "%" + q + "%"
		query += ` AND (UPPER(t.code) LIKE ? OR UPPER(t.batch_note) LIKE ? OR UPPER(COALESCE(u.email,'')) LIKE ?)`
		args = append(args, like, like, like)
	}
	query += ` ORDER BY t.created_at DESC LIMIT 300`

	rows, err := s.Store.DB.Query(query, args...)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "查询卡密列表失败")
		return
	}
	defer rows.Close()

	tokens := make([]map[string]any, 0)
	for rows.Next() {
		var code, st, note, usedBy, usedEmail string
		var days int
		var createdAt int64
		var usedAt sqlNullInt64
		if err := rows.Scan(&code, &days, &st, &note, &createdAt, &usedBy, &usedAt, &usedEmail); err != nil {
			continue
		}
		var ua any
		if usedAt.Valid {
			ua = usedAt.Int64
		}
		tokens = append(tokens, map[string]any{
			"code":         code,
			"durationDays": days,
			"status":       st,
			"batchNote":    note,
			"createdAt":    createdAt,
			"usedBy":       usedBy,
			"usedByEmail":  usedEmail,
			"usedAt":       ua,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "tokens": tokens})
}

// POST /api/v1/admin/vip/tokens/generate
// Supports both batch random generation (count 1..200) and custom key creation (customCode).
func (s *Server) handleAdminGenerateVipTokens(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Count        int    `json:"count"`
		DurationDays int    `json:"durationDays"`
		CustomCode   string `json:"customCode"`
		Prefix       string `json:"prefix"`
		BatchNote    string `json:"batchNote"`
	}
	if err := readJSON(r, 8*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "参数格式错误")
		return
	}
	if body.DurationDays <= 0 || body.DurationDays > 36500 {
		writeErr(w, http.StatusBadRequest, "INVALID_DAYS", "天数需在 1～36500 之间（36500=永久）")
		return
	}

	adminID := currentUserID(r)
	nowMs := time.Now().UnixMilli()
	note := strings.TrimSpace(body.BatchNote)
	customCode := strings.ToUpper(strings.TrimSpace(body.CustomCode))

	generated := make([]string, 0)

	if customCode != "" {
		if len(customCode) < 4 || len(customCode) > 64 {
			writeErr(w, http.StatusBadRequest, "INVALID_CODE", "自定义卡密长度需在 4～64 位之间")
			return
		}
		_, err := s.Store.DB.Exec(
			`INSERT INTO vip_tokens(code, duration_days, status, batch_note, created_by, created_at)
			 VALUES(?, ?, 'unused', ?, ?, ?)`,
			customCode, body.DurationDays, note, adminID, nowMs,
		)
		if err != nil {
			writeErr(w, http.StatusConflict, "CODE_EXISTS", "该自定义卡密已存在")
			return
		}
		generated = append(generated, customCode)
	} else {
		count := body.Count
		if count <= 0 || count > 200 {
			writeErr(w, http.StatusBadRequest, "INVALID_COUNT", "单次批量生成数量需在 1～200 之间")
			return
		}
		tx, err := s.Store.DB.Begin()
		if err != nil {
			writeErr(w, http.StatusInternalServerError, "DB_ERROR", "开启事务失败")
			return
		}
		defer tx.Rollback()

		for i := 0; i < count; i++ {
			var code string
			for tries := 0; tries < 10; tries++ {
				candidate := generateVipCode(body.Prefix)
				_, err := tx.Exec(
					`INSERT INTO vip_tokens(code, duration_days, status, batch_note, created_by, created_at)
					 VALUES(?, ?, 'unused', ?, ?, ?)`,
					candidate, body.DurationDays, note, adminID, nowMs,
				)
				if err == nil {
					code = candidate
					break
				}
			}
			if code != "" {
				generated = append(generated, code)
			}
		}
		if err := tx.Commit(); err != nil {
			writeErr(w, http.StatusInternalServerError, "DB_ERROR", "提交卡密生成失败")
			return
		}
	}

	s.Store.WriteAudit(adminID, "vip_tokens_generate", "", map[string]any{
		"count":        len(generated),
		"durationDays": body.DurationDays,
		"custom":       customCode != "",
		"batchNote":    note,
	}, security.ClientIP(r))

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":           true,
		"durationDays": body.DurationDays,
		"codes":        generated,
	})
}

// DELETE /api/v1/admin/vip/tokens/{code}
func (s *Server) handleAdminDeleteVipToken(w http.ResponseWriter, r *http.Request) {
	code := strings.ToUpper(strings.TrimSpace(r.PathValue("code")))
	if code == "" {
		writeErr(w, http.StatusBadRequest, "EMPTY_CODE", "缺少卡密")
		return
	}
	_, _ = s.Store.DB.Exec(`DELETE FROM vip_tokens WHERE code = ?`, code)
	s.Store.WriteAudit(currentUserID(r), "vip_token_delete", "", map[string]any{"code": code}, security.ClientIP(r))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}
