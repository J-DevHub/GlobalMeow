package api

import (
	"database/sql"
	"io"
	"net/http"
	"path/filepath"
	"strings"
	"time"

	"globalmeow-server/internal/media"
)

type UserProfileDTO struct {
	ID                 string         `json:"id"`
	Email              string         `json:"email"`
	Nickname           string         `json:"nickname"`
	Bio                string         `json:"bio"`
	AvatarURL          string         `json:"avatarUrl"`
	Role               string         `json:"role"`
	Status             string         `json:"status"`
	LeaderboardVisible bool           `json:"leaderboardVisible"`
	CreatedAt          int64          `json:"createdAt"`
	Subscription       map[string]any `json:"subscription"`
}

func (s *Server) loadUserProfile(uid string) *UserProfileDTO {
	var u UserProfileDTO
	var avatarFile string
	var lbVis int
	err := s.Store.DB.QueryRow(
		`SELECT id, email, nickname, bio, avatar_file, role, status, leaderboard_visible, created_at
		 FROM users WHERE id = ?`,
		uid,
	).Scan(&u.ID, &u.Email, &u.Nickname, &u.Bio, &avatarFile, &u.Role, &u.Status, &lbVis, &u.CreatedAt)
	if err != nil {
		return nil
	}
	u.LeaderboardVisible = lbVis == 1
	if avatarFile != "" {
		u.AvatarURL = "/api/v1/avatars/" + avatarFile
	}
	u.Subscription = s.loadUserSubscription(uid)
	return &u
}

func (s *Server) loadUserSubscription(uid string) map[string]any {
	var plan, status, source, note string
	var startsAt int64
	var expiresAt sql.NullInt64
	err := s.Store.DB.QueryRow(
		`SELECT plan_code, status, starts_at, expires_at, source, note FROM subscriptions WHERE user_id = ?`,
		uid,
	).Scan(&plan, &status, &startsAt, &expiresAt, &source, &note)
	if err != nil {
		return map[string]any{
			"planCode": "free",
			"status":   "none",
			"isVip":    false,
		}
	}
	now := time.Now().UnixMilli()
	active := status == "active" && (plan == "lifetime" || !expiresAt.Valid || expiresAt.Int64 > now)
	if status == "active" && expiresAt.Valid && expiresAt.Int64 <= now && plan != "lifetime" {
		status = "expired"
	}
	var exp any
	if expiresAt.Valid {
		exp = expiresAt.Int64
	}
	return map[string]any{
		"planCode":  plan,
		"status":    status,
		"isVip":     active && plan != "free",
		"startsAt":  startsAt,
		"expiresAt": exp,
		"source":    source,
		"note":      note,
	}
}

func (s *Server) handleGetMe(w http.ResponseWriter, r *http.Request) {
	profile := s.loadUserProfile(currentUserID(r))
	if profile == nil {
		writeErr(w, http.StatusNotFound, "USER_NOT_FOUND", "用户不存在")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "user": profile})
}

func (s *Server) handleUpdateMe(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Nickname           *string `json:"nickname"`
		Bio                *string `json:"bio"`
		LeaderboardVisible *bool   `json:"leaderboardVisible"`
	}
	if err := readJSON(r, 8*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "请求参数格式错误")
		return
	}
	uid := currentUserID(r)
	if body.Nickname != nil {
		nick := strings.TrimSpace(*body.Nickname)
		if len([]rune(nick)) < 1 || len([]rune(nick)) > 24 {
			writeErr(w, http.StatusBadRequest, "INVALID_NICKNAME", "昵称长度需在 1～24 个字符之间")
			return
		}
		_, _ = s.Store.DB.Exec(`UPDATE users SET nickname = ? WHERE id = ?`, nick, uid)
	}
	if body.Bio != nil {
		bio := strings.TrimSpace(*body.Bio)
		if len([]rune(bio)) > 160 {
			bio = string([]rune(bio)[:160])
		}
		_, _ = s.Store.DB.Exec(`UPDATE users SET bio = ? WHERE id = ?`, bio, uid)
	}
	if body.LeaderboardVisible != nil {
		v := 0
		if *body.LeaderboardVisible {
			v = 1
		}
		_, _ = s.Store.DB.Exec(`UPDATE users SET leaderboard_visible = ? WHERE id = ?`, v, uid)
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "user": s.loadUserProfile(uid)})
}

func (s *Server) handleUploadAvatar(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, media.MaxAvatarBytes+1024*1024)
	if err := r.ParseMultipartForm(media.MaxAvatarBytes); err != nil {
		writeErr(w, http.StatusBadRequest, "FILE_TOO_LARGE", "头像不能超过 5 MB")
		return
	}
	file, _, err := r.FormFile("avatar")
	if err != nil {
		writeErr(w, http.StatusBadRequest, "MISSING_FILE", "请上传 avatar 文件字段")
		return
	}
	defer file.Close()

	raw, err := io.ReadAll(io.LimitReader(file, media.MaxAvatarBytes+1))
	if err != nil {
		writeErr(w, http.StatusBadRequest, "READ_ERROR", "读取图片失败")
		return
	}

	uid := currentUserID(r)
	var oldAvatar string
	_ = s.Store.DB.QueryRow(`SELECT avatar_file FROM users WHERE id = ?`, uid).Scan(&oldAvatar)

	newFile, err := media.SaveAvatarThumbnail(s.Cfg.AvatarDir, oldAvatar, raw)
	if err != nil {
		writeErr(w, http.StatusBadRequest, "AVATAR_ERROR", err.Error())
		return
	}
	_, _ = s.Store.DB.Exec(`UPDATE users SET avatar_file = ? WHERE id = ?`, newFile, uid)

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":        true,
		"avatarUrl": "/api/v1/avatars/" + newFile,
		"user":      s.loadUserProfile(uid),
	})
}

func (s *Server) handleServeAvatar(w http.ResponseWriter, r *http.Request) {
	name := filepath.Base(r.PathValue("filename"))
	if name == "" || name == "." || name == "/" {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Cache-Control", "public, max-age=86400, immutable")
	http.ServeFile(w, r, filepath.Join(s.Cfg.AvatarDir, name))
}
