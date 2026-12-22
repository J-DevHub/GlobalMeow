package api

import (
	"encoding/json"
	"net/http"
	"os"
	"time"
)

type systemUpdateStatus struct {
	State      string `json:"state"` // idle | queued | running | success | error
	StartedAt  int64  `json:"startedAt,omitempty"`
	FinishedAt int64  `json:"finishedAt,omitempty"`
	Message    string `json:"message,omitempty"`
}

func (s *Server) handleAdminSystemUpdateStatus(w http.ResponseWriter, r *http.Request) {
	_, statusPath, logPath, heartbeatPath := s.updaterPaths()

	online := false
	if info, err := os.Stat(heartbeatPath); err == nil {
		online = time.Since(info.ModTime()) <= 90*time.Second
	}

	st := systemUpdateStatus{State: "idle"}
	if raw, err := os.ReadFile(statusPath); err == nil {
		_ = json.Unmarshal(raw, &st)
		if st.State == "" {
			st.State = "idle"
		}
	}

	logText := ""
	if raw, err := os.ReadFile(logPath); err == nil {
		if len(raw) > 16*1024 {
			raw = raw[len(raw)-16*1024:]
		}
		logText = string(raw)
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":          true,
		"version":     readCurrentServerVersion(),
		"agentOnline": online,
		"status":      st,
		"log":         logText,
	})
}

func (s *Server) handleAdminSystemUpdateTrigger(w http.ResponseWriter, r *http.Request) {
	triggerPath, statusPath, _, heartbeatPath := s.updaterPaths()
	if info, err := os.Stat(heartbeatPath); err != nil || time.Since(info.ModTime()) > 90*time.Second {
		writeErr(w, http.StatusServiceUnavailable, "UPDATER_OFFLINE", "宿主机升级 Agent 未在线，请先在服务器运行：sudo bash deploy/install-updater.sh")
		return
	}
	if err := os.WriteFile(triggerPath, []byte(time.Now().UTC().Format(time.RFC3339)), 0o644); err != nil {
		writeErr(w, http.StatusInternalServerError, "TRIGGER_ERROR", "写入升级指令失败")
		return
	}
	st := systemUpdateStatus{
		State:     "queued",
		StartedAt: time.Now().UnixMilli(),
		Message:   "已排队，宿主机 Agent 将在 3 秒内拉取最新代码并重建 Docker 容器...",
	}
	b, _ := json.Marshal(st)
	_ = os.WriteFile(statusPath, b, 0o644)
	s.Store.WriteAudit(currentUserID(r), "system_update_trigger", "", map[string]any{}, r.RemoteAddr)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "status": st})
}
