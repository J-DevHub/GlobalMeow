package api

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"

	"globalmeow-server/internal/config"
	"globalmeow-server/internal/security"
	"globalmeow-server/internal/store"
)

type contextKey string

const (
	ctxUserID contextKey = "userID"
	ctxRole   contextKey = "role"
)

type Server struct {
	Cfg     config.Config
	Store   *store.Store
	Limiter *security.RateLimiter
	Mux     *http.ServeMux
}

func NewServer(cfg config.Config, st *store.Store) *Server {
	s := &Server{
		Cfg:     cfg,
		Store:   st,
		Limiter: security.NewRateLimiter(),
		Mux:     http.NewServeMux(),
	}
	s.routes()
	return s
}

func (s *Server) routes() {
	// Public health & info
	s.Mux.HandleFunc("GET /api/v1/health", s.handleHealth)
	s.Mux.HandleFunc("GET /api/v1/avatars/{filename}", s.handleServeAvatar)

	// Auth
	s.Mux.HandleFunc("POST /api/v1/auth/send-code", s.handleSendEmailCode)
	s.Mux.HandleFunc("POST /api/v1/auth/register", s.handleRegister)
	s.Mux.HandleFunc("POST /api/v1/auth/login", s.handleLogin)
	s.Mux.HandleFunc("POST /api/v1/auth/refresh", s.handleRefresh)
	s.Mux.HandleFunc("POST /api/v1/auth/reset-password", s.handleResetPassword)
	s.Mux.HandleFunc("POST /api/v1/auth/logout", s.requireAuth(s.handleLogout))

	// Profile & Avatar
	s.Mux.HandleFunc("GET /api/v1/profile/me", s.requireAuth(s.handleGetMe))
	s.Mux.HandleFunc("PUT /api/v1/profile/me", s.requireAuth(s.handleUpdateMe))
	s.Mux.HandleFunc("POST /api/v1/profile/avatar", s.requireAuth(s.handleUploadAvatar))

	// Sync (extensible across modules & languages)
	s.Mux.HandleFunc("POST /api/v1/sync/push", s.requireAuth(s.handleSyncPush))
	s.Mux.HandleFunc("GET /api/v1/sync/pull", s.requireAuth(s.handleSyncPull))

	// Social
	s.Mux.HandleFunc("GET /api/v1/social/search", s.requireAuth(s.handleSearchUsers))
	s.Mux.HandleFunc("GET /api/v1/social/friends", s.requireAuth(s.handleListFriends))
	s.Mux.HandleFunc("POST /api/v1/social/friends/request", s.requireAuth(s.handleFriendRequest))
	s.Mux.HandleFunc("POST /api/v1/social/friends/{id}/respond", s.requireAuth(s.handleFriendRespond))
	s.Mux.HandleFunc("DELETE /api/v1/social/friends/{id}", s.requireAuth(s.handleFriendDelete))
	s.Mux.HandleFunc("GET /api/v1/social/leaderboard", s.requireAuth(s.handleLeaderboard))

	// VIP Redeem
	s.Mux.HandleFunc("POST /api/v1/vip/redeem", s.requireAuth(s.handleRedeemVip))

	// Admin APIs
	s.Mux.HandleFunc("GET /api/v1/admin/overview", s.requireAdmin(s.handleAdminOverview))
	s.Mux.HandleFunc("GET /api/v1/admin/users", s.requireAdmin(s.handleAdminListUsers))
	s.Mux.HandleFunc("POST /api/v1/admin/users/{id}/subscription", s.requireAdmin(s.handleAdminSetSubscription))
	s.Mux.HandleFunc("DELETE /api/v1/admin/users/{id}/subscription", s.requireAdmin(s.handleAdminDeleteSubscription))
	s.Mux.HandleFunc("POST /api/v1/admin/users/{id}/ban", s.requireAdmin(s.handleAdminBanUser))
	s.Mux.HandleFunc("DELETE /api/v1/admin/users/{id}", s.requireAdmin(s.handleAdminDeleteUser))
	s.Mux.HandleFunc("GET /api/v1/admin/vip/tokens", s.requireAdmin(s.handleAdminListVipTokens))
	s.Mux.HandleFunc("POST /api/v1/admin/vip/tokens/generate", s.requireAdmin(s.handleAdminGenerateVipTokens))
	s.Mux.HandleFunc("DELETE /api/v1/admin/vip/tokens/{code}", s.requireAdmin(s.handleAdminDeleteVipToken))
	s.Mux.HandleFunc("GET /api/v1/admin/settings", s.requireAdmin(s.handleAdminGetSettings))
	s.Mux.HandleFunc("PUT /api/v1/admin/settings", s.requireAdmin(s.handleAdminUpdateSettings))
	s.Mux.HandleFunc("POST /api/v1/admin/smtp/test", s.requireAdmin(s.handleAdminTestSMTP))
	s.Mux.HandleFunc("GET /api/v1/admin/audit", s.requireAdmin(s.handleAdminAuditLogs))

	// Admin Encrypted Backup & Migration
	s.Mux.HandleFunc("POST /api/v1/admin/backup/export", s.requireAdmin(s.handleAdminExportBackup))
	s.Mux.HandleFunc("POST /api/v1/admin/backup/restore", s.requireAdmin(s.handleAdminRestoreBackup))

	// Admin One-Click Updater (ISSH style)
	s.Mux.HandleFunc("GET /api/v1/admin/system/update/status", s.requireAdmin(s.handleAdminSystemUpdateStatus))
	s.Mux.HandleFunc("POST /api/v1/admin/system/update/trigger", s.requireAdmin(s.handleAdminSystemUpdateTrigger))

	// Embedded Web Admin Panel
	s.Mux.HandleFunc("GET /admin", s.handleAdminPage)
	s.Mux.HandleFunc("GET /admin/", s.handleAdminPage)
}

func (s *Server) Handler() http.Handler {
	return s.withCORS(s.Mux)
}

func (s *Server) withCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		origin := s.Cfg.CORSOrigin
		if origin == "" {
			origin = "*"
		}
		w.Header().Set("Access-Control-Allow-Origin", origin)
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Authorization, Content-Type, X-Device-Id")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":      true,
		"service": "globalmeow-server",
		"version": readCurrentServerVersion(),
		"time":    time.Now().UTC().Format(time.RFC3339),
	})
}

func (s *Server) signAccessToken(userID, role string) (string, error) {
	claims := jwt.MapClaims{
		"sub":  userID,
		"role": role,
		"exp":  time.Now().Add(2 * time.Hour).Unix(),
		"iat":  time.Now().Unix(),
	}
	t := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	return t.SignedString([]byte(s.Cfg.JWTSecret))
}

func (s *Server) parseToken(tokenStr string) (string, string, error) {
	t, err := jwt.Parse(tokenStr, func(tok *jwt.Token) (any, error) {
		if _, ok := tok.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, errors.New("unexpected signing method")
		}
		return []byte(s.Cfg.JWTSecret), nil
	})
	if err != nil || !t.Valid {
		return "", "", errors.New("invalid token")
	}
	claims, ok := t.Claims.(jwt.MapClaims)
	if !ok {
		return "", "", errors.New("invalid claims")
	}
	uid, _ := claims["sub"].(string)
	role, _ := claims["role"].(string)
	if uid == "" {
		return "", "", errors.New("missing subject")
	}
	return uid, role, nil
}

func (s *Server) requireAuth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		auth := r.Header.Get("Authorization")
		if !strings.HasPrefix(auth, "Bearer ") {
			writeErr(w, http.StatusUnauthorized, "UNAUTHORIZED", "请先登录")
			return
		}
		uid, role, err := s.parseToken(strings.TrimPrefix(auth, "Bearer "))
		if err != nil {
			writeErr(w, http.StatusUnauthorized, "TOKEN_INVALID", "登录已过期，请重新登录")
			return
		}
		var status, dbRole string
		err = s.Store.DB.QueryRow(`SELECT status, role FROM users WHERE id = ?`, uid).Scan(&status, &dbRole)
		if err != nil {
			writeErr(w, http.StatusUnauthorized, "USER_NOT_FOUND", "账号不存在")
			return
		}
		if status != "active" {
			writeErr(w, http.StatusForbidden, "USER_BANNED", "账号已被封禁")
			return
		}
		ctx := context.WithValue(r.Context(), ctxUserID, uid)
		ctx = context.WithValue(ctx, ctxRole, dbRole)
		_ = role
		next(w, r.WithContext(ctx))
	}
}

func (s *Server) requireAdmin(next http.HandlerFunc) http.HandlerFunc {
	return s.requireAuth(func(w http.ResponseWriter, r *http.Request) {
		if currentRole(r) != "admin" {
			writeErr(w, http.StatusForbidden, "FORBIDDEN", "需要管理员权限")
			return
		}
		next(w, r)
	})
}

func currentUserID(r *http.Request) string {
	v, _ := r.Context().Value(ctxUserID).(string)
	return v
}

func currentRole(r *http.Request) string {
	v, _ := r.Context().Value(ctxRole).(string)
	return v
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func writeErr(w http.ResponseWriter, code int, errCode, msg string) {
	writeJSON(w, code, map[string]any{
		"ok":    false,
		"code":  errCode,
		"error": msg,
	})
}

func readJSON(r *http.Request, maxBytes int64, dst any) error {
	defer r.Body.Close()
	r.Body = http.MaxBytesReader(nil, r.Body, maxBytes)
	dec := json.NewDecoder(r.Body)
	return dec.Decode(dst)
}

func randomHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func readCurrentServerVersion() string {
	for _, p := range []string{"/app/VERSION", "server/VERSION", "VERSION"} {
		if raw, err := os.ReadFile(p); err == nil {
			v := strings.TrimSpace(string(raw))
			if v != "" {
				if !strings.HasPrefix(v, "v") {
					return "v" + v
				}
				return v
			}
		}
	}
	return "dev"
}

func (s *Server) updaterPaths() (triggerPath, statusPath, logPath, heartbeatPath string) {
	dir := s.Cfg.DataDir
	return filepath.Join(dir, ".update-trigger"),
		filepath.Join(dir, ".update-status.json"),
		filepath.Join(dir, ".update.log"),
		filepath.Join(dir, ".updater-heartbeat")
}
