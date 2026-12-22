package api

import (
	"database/sql"
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"time"

	"globalmeow-server/internal/crypto"
)

type SyncRecordInput struct {
	Namespace     string          `json:"namespace"`
	LangCode      string          `json:"lang_code"`
	EntityID      string          `json:"entity_id"`
	UpdatedAt     int64           `json:"updated_at"`
	Deleted       bool            `json:"deleted"`
	SchemaVersion int             `json:"schema_version"`
	Payload       json.RawMessage `json:"payload"`
}

func isSecretNamespace(ns string) bool {
	return strings.HasPrefix(strings.ToLower(strings.TrimSpace(ns)), "secrets.")
}

func (s *Server) handleSyncPush(w http.ResponseWriter, r *http.Request) {
	var body struct {
		ProtocolVersion int               `json:"protocol_version"`
		DeviceID        string            `json:"device_id"`
		Changes         []SyncRecordInput `json:"changes"`
	}
	if err := readJSON(r, 8*1024*1024, &body); err != nil {
		writeErr(w, http.StatusBadRequest, "BAD_JSON", "同步数据格式错误")
		return
	}
	if len(body.Changes) > 1000 {
		writeErr(w, http.StatusBadRequest, "BATCH_TOO_LARGE", "单次同步最多 1000 条记录")
		return
	}

	uid := currentUserID(r)
	nowMs := time.Now().UnixMilli()
	accepted := 0
	skipped := 0

	tx, err := s.Store.DB.Begin()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "开启同步事务失败")
		return
	}
	defer tx.Rollback()

	for _, ch := range body.Changes {
		ns := strings.TrimSpace(ch.Namespace)
		eid := strings.TrimSpace(ch.EntityID)
		lang := strings.TrimSpace(ch.LangCode)
		if ns == "" || eid == "" {
			skipped++
			continue
		}
		if lang == "" {
			lang = "global"
		}
		if ch.SchemaVersion <= 0 {
			ch.SchemaVersion = 1
		}
		ts := ch.UpdatedAt
		if ts <= 0 {
			ts = nowMs
		}

		// LWW check against existing record
		var existingUpdated int64
		err := tx.QueryRow(
			`SELECT updated_at FROM sync_records WHERE user_id = ? AND namespace = ? AND lang_code = ? AND entity_id = ?`,
			uid, ns, lang, eid,
		).Scan(&existingUpdated)
		if err == nil && ts < existingUpdated {
			skipped++
			continue
		}

		payloadStr := string(ch.Payload)
		if payloadStr == "" {
			payloadStr = "{}"
		}
		if isSecretNamespace(ns) {
			enc, err := crypto.EncryptString(payloadStr, s.Cfg.MasterKey)
			if err != nil {
				writeErr(w, http.StatusInternalServerError, "CRYPTO_ERROR", "加密敏感同步数据失败")
				return
			}
			payloadStr = enc
		}

		delFlag := 0
		if ch.Deleted {
			delFlag = 1
		}

		// Delete-then-insert ensures seq strictly increments on update for cursor-based pull
		if err == nil {
			_, _ = tx.Exec(
				`DELETE FROM sync_records WHERE user_id = ? AND namespace = ? AND lang_code = ? AND entity_id = ?`,
				uid, ns, lang, eid,
			)
		}
		_, err = tx.Exec(
			`INSERT INTO sync_records(user_id, namespace, lang_code, entity_id, updated_at, deleted, schema_version, payload_blob)
			 VALUES(?, ?, ?, ?, ?, ?, ?, ?)`,
			uid, ns, lang, eid, ts, delFlag, ch.SchemaVersion, payloadStr,
		)
		if err != nil {
			writeErr(w, http.StatusInternalServerError, "DB_ERROR", "写入同步记录失败")
			return
		}

		// Update leaderboard daily score aggregate when vocab.daily_stats arrives
		if ns == "vocab.daily_stats" && !ch.Deleted {
			var ds struct {
				Date         string `json:"date"`
				NewCount     int    `json:"new_count"`
				ReviewCount  int    `json:"review_count"`
				CorrectCount int    `json:"correct_count"`
				StreakDays   int    `json:"streak_days"`
			}
			if json.Unmarshal(ch.Payload, &ds) == nil && ds.Date != "" {
				if ds.NewCount > 500 {
					ds.NewCount = 500
				}
				if ds.ReviewCount > 2000 {
					ds.ReviewCount = 2000
				}
				_, _ = tx.Exec(
					`INSERT INTO user_daily_scores(user_id, lang_code, date, new_count, review_count, correct_count, streak_days, updated_at)
					 VALUES(?, ?, ?, ?, ?, ?, ?, ?)
					 ON CONFLICT(user_id, lang_code, date) DO UPDATE SET
					   new_count = MAX(new_count, excluded.new_count),
					   review_count = MAX(review_count, excluded.review_count),
					   correct_count = MAX(correct_count, excluded.correct_count),
					   streak_days = MAX(streak_days, excluded.streak_days),
					   updated_at = excluded.updated_at`,
					uid, lang, ds.Date, ds.NewCount, ds.ReviewCount, ds.CorrectCount, ds.StreakDays, ts,
				)
			}
		}

		accepted++
	}

	if err := tx.Commit(); err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "提交同步事务失败")
		return
	}

	var latestSeq sql.NullInt64
	_ = s.Store.DB.QueryRow(`SELECT MAX(seq) FROM sync_records WHERE user_id = ?`, uid).Scan(&latestSeq)

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":       true,
		"accepted": accepted,
		"skipped":  skipped,
		"cursor":   latestSeq.Int64,
	})
}

func (s *Server) handleSyncPull(w http.ResponseWriter, r *http.Request) {
	uid := currentUserID(r)
	q := r.URL.Query()
	sinceSeq, _ := strconv.ParseInt(q.Get("since_seq"), 10, 64)
	limit, _ := strconv.Atoi(q.Get("limit"))
	if limit <= 0 || limit > 1000 {
		limit = 500
	}
	nsFilter := strings.TrimSpace(q.Get("namespace"))
	langFilter := strings.TrimSpace(q.Get("lang_code"))

	query := `SELECT seq, namespace, lang_code, entity_id, updated_at, deleted, schema_version, payload_blob
	          FROM sync_records WHERE user_id = ? AND seq > ?`
	args := []any{uid, sinceSeq}
	if nsFilter != "" {
		query += ` AND namespace = ?`
		args = append(args, nsFilter)
	}
	if langFilter != "" {
		query += ` AND lang_code = ?`
		args = append(args, langFilter)
	}
	query += ` ORDER BY seq ASC LIMIT ?`
	args = append(args, limit)

	rows, err := s.Store.DB.Query(query, args...)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "DB_ERROR", "查询同步变更失败")
		return
	}
	defer rows.Close()

	changes := make([]map[string]any, 0)
	nextCursor := sinceSeq
	for rows.Next() {
		var seq, updatedAt int64
		var ns, lang, eid, blob string
		var deleted, schemaVer int
		if err := rows.Scan(&seq, &ns, &lang, &eid, &updatedAt, &deleted, &schemaVer, &blob); err != nil {
			continue
		}
		if seq > nextCursor {
			nextCursor = seq
		}
		if isSecretNamespace(ns) {
			if dec, err := crypto.DecryptString(blob, s.Cfg.MasterKey); err == nil {
				blob = dec
			}
		}
		var payload any = map[string]any{}
		_ = json.Unmarshal([]byte(blob), &payload)
		changes = append(changes, map[string]any{
			"seq":            seq,
			"namespace":      ns,
			"lang_code":      lang,
			"entity_id":      eid,
			"updated_at":     updatedAt,
			"deleted":        deleted == 1,
			"schema_version": schemaVer,
			"payload":        payload,
		})
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":               true,
		"protocol_version": 1,
		"cursor":           nextCursor,
		"has_more":         len(changes) == limit,
		"changes":          changes,
	})
}
