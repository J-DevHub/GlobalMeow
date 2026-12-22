package api

import (
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
)

func (s *Server) handleSearchUsers(w http.ResponseWriter, r *http.Request) {
	q := strings.TrimSpace(r.URL.Query().Get("q"))
	if q == "" {
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "users": []any{}})
		return
	}
	me := currentUserID(r)
	like := "%" + q + "%"
	rows, err := s.Store.DB.Query(
		`SELECT id, nickname, bio, avatar_file FROM users
		 WHERE status = 'active' AND id != ? AND (id = ? OR email = ? OR nickname LIKE ?)
		 LIMIT 20`,
		me, q, strings.ToLower(q), like,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "搜索用户失败")
		return
	}
	defer rows.Close()

	list := make([]map[string]any, 0)
	for rows.Next() {
		var id, nick, bio, av string
		if err := rows.Scan(&id, &nick, &bio, &av); err != nil {
			continue
		}
		url := ""
		if av != "" {
			url = "/api/v1/avatars/" + av
		}
		list = append(list, map[string]any{
			"id":        id,
			"nickname":  nick,
			"bio":       bio,
			"avatarUrl": url,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "users": list})
}

func (s *Server) handleListFriends(w http.ResponseWriter, r *http.Request) {
	me := currentUserID(r)
	rows, err := s.Store.DB.Query(
		`SELECT f.id, f.requester_id, f.addressee_id, f.status, f.updated_at,
		        u.id, u.nickname, u.bio, u.avatar_file
		 FROM friendships f
		 JOIN users u ON u.id = CASE WHEN f.requester_id = ? THEN f.addressee_id ELSE f.requester_id END
		 WHERE (f.requester_id = ? OR f.addressee_id = ?) AND u.status = 'active'
		 ORDER BY f.updated_at DESC`,
		me, me, me,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "读取好友列表失败")
		return
	}
	defer rows.Close()

	friends := make([]map[string]any, 0)
	incoming := make([]map[string]any, 0)
	outgoing := make([]map[string]any, 0)
	for rows.Next() {
		var fid, reqID, addID, status, uid, nick, bio, av string
		var updatedAt int64
		if err := rows.Scan(&fid, &reqID, &addID, &status, &updatedAt, &uid, &nick, &bio, &av); err != nil {
			continue
		}
		url := ""
		if av != "" {
			url = "/api/v1/avatars/" + av
		}
		item := map[string]any{
			"friendshipId": fid,
			"status":       status,
			"updatedAt":    updatedAt,
			"user": map[string]any{
				"id":        uid,
				"nickname":  nick,
				"bio":       bio,
				"avatarUrl": url,
			},
		}
		switch status {
		case "accepted":
			friends = append(friends, item)
		case "pending":
			if addID == me {
				incoming = append(incoming, item)
			} else {
				outgoing = append(outgoing, item)
			}
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":       true,
		"friends":  friends,
		"incoming": incoming,
		"outgoing": outgoing,
	})
}

func (s *Server) handleFriendRequest(w http.ResponseWriter, r *http.Request) {
	var body struct {
		TargetUserID string `json:"targetUserId"`
	}
	if err := readJSON(r, 4*1024, &body); err != nil || strings.TrimSpace(body.TargetUserID) == "" {
		writeErr(w, http.StatusBadRequest, "BAD_REQUEST", "缺少目标用户 ID")
		return
	}
	me := currentUserID(r)
	target := strings.TrimSpace(body.TargetUserID)
	if me == target {
		writeErr(w, http.StatusBadRequest, "SELF_FRIEND", "不能添加自己为好友")
		return
	}
	var exists int
	if err := s.Store.DB.QueryRow(`SELECT COUNT(*) FROM users WHERE id = ? AND status = 'active'`, target).Scan(&exists); err != nil || exists == 0 {
		writeErr(w, http.StatusNotFound, "USER_NOT_FOUND", "目标用户不存在")
		return
	}
	var existingID string
	err := s.Store.DB.QueryRow(
		`SELECT id FROM friendships
		 WHERE (requester_id = ? AND addressee_id = ?) OR (requester_id = ? AND addressee_id = ?)`,
		me, target, target, me,
	).Scan(&existingID)
	if err == nil {
		writeErr(w, http.StatusConflict, "ALREADY_EXISTS", "好友关系或申请已存在")
		return
	}
	now := time.Now().UnixMilli()
	id := "fr_" + uuid.NewString()
	_, err = s.Store.DB.Exec(
		`INSERT INTO friendships(id, requester_id, addressee_id, status, created_at, updated_at)
		 VALUES(?, ?, ?, 'pending', ?, ?)`,
		id, me, target, now, now,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "发送好友申请失败")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "friendshipId": id})
}

func (s *Server) handleFriendRespond(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	var body struct {
		Accept bool `json:"accept"`
	}
	if err := readJSON(r, 2*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "参数错误")
		return
	}
	me := currentUserID(r)
	if body.Accept {
		res, err := s.Store.DB.Exec(
			`UPDATE friendships SET status = 'accepted', updated_at = ?
			 WHERE id = ? AND addressee_id = ? AND status = 'pending'`,
			time.Now().UnixMilli(), id, me,
		)
		if err != nil {
			writeErr(w, http.StatusInternalServerError, "DB_ERROR", "操作失败")
			return
		}
		if n, _ := res.RowsAffected(); n == 0 {
			writeErr(w, http.StatusNotFound, "NOT_FOUND", "申请不存在")
			return
		}
	} else {
		_, _ = s.Store.DB.Exec(`DELETE FROM friendships WHERE id = ? AND addressee_id = ? AND status = 'pending'`, id, me)
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleFriendDelete(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	me := currentUserID(r)
	_, _ = s.Store.DB.Exec(
		`DELETE FROM friendships WHERE id = ? AND (requester_id = ? OR addressee_id = ?)`,
		id, me, me,
	)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleLeaderboard(w http.ResponseWriter, r *http.Request) {
	me := currentUserID(r)
	q := r.URL.Query()
	scope := q.Get("scope")       // all | friends
	period := q.Get("period")     // daily | weekly | streak
	lang := q.Get("lang_code")    // default en
	if lang == "" {
		lang = "en"
	}

	now := time.Now()
	today := now.Format("2006-01-02")
	weekStart := now.AddDate(0, 0, -6).Format("2006-01-02")

	var query string
	var args []any
	if period == "streak" {
		query = `SELECT u.id, u.nickname, u.avatar_file, MAX(d.streak_days) AS score
		         FROM users u
		         JOIN user_daily_scores d ON d.user_id = u.id
		         WHERE u.status = 'active' AND u.leaderboard_visible = 1 AND d.lang_code = ?`
		args = append(args, lang)
	} else if period == "weekly" {
		query = `SELECT u.id, u.nickname, u.avatar_file, SUM(d.new_count + d.review_count) AS score
		         FROM users u
		         JOIN user_daily_scores d ON d.user_id = u.id
		         WHERE u.status = 'active' AND u.leaderboard_visible = 1 AND d.lang_code = ? AND d.date >= ?`
		args = append(args, lang, weekStart)
	} else {
		query = `SELECT u.id, u.nickname, u.avatar_file, (d.new_count + d.review_count) AS score
		         FROM users u
		         JOIN user_daily_scores d ON d.user_id = u.id
		         WHERE u.status = 'active' AND u.leaderboard_visible = 1 AND d.lang_code = ? AND d.date = ?`
		args = append(args, lang, today)
	}

	if scope == "friends" {
		query += ` AND (u.id = ? OR u.id IN (
		             SELECT CASE WHEN requester_id = ? THEN addressee_id ELSE requester_id END
		             FROM friendships WHERE status = 'accepted' AND (requester_id = ? OR addressee_id = ?)
		          ))`
		args = append(args, me, me, me, me)
	}

	query += ` GROUP BY u.id ORDER BY score DESC LIMIT 50`

	rows, err := s.Store.DB.Query(query, args...)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "加载排行榜失败")
		return
	}
	type rawBoard struct {
		uid, nick, av string
		score         int
	}
	rawRows := make([]rawBoard, 0)
	for rows.Next() {
		var b rawBoard
		if err := rows.Scan(&b.uid, &b.nick, &b.av, &b.score); err != nil {
			continue
		}
		rawRows = append(rawRows, b)
	}
	_ = rows.Close()

	list := make([]map[string]any, 0, len(rawRows))
	for i, b := range rawRows {
		url := ""
		if b.av != "" {
			url = "/api/v1/avatars/" + b.av
		}
		sub := s.loadUserSubscription(b.uid)
		list = append(list, map[string]any{
			"rank":      i + 1,
			"userId":    b.uid,
			"nickname":  b.nick,
			"avatarUrl": url,
			"score":     b.score,
			"isVip":     sub["isVip"],
			"isMe":      b.uid == me,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":     true,
		"scope":  scope,
		"period": period,
		"items":  list,
	})
}
