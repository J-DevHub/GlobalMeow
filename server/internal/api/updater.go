package api

import (
	"encoding/json"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"
)

type systemUpdateStatus struct {
	State      string `json:"state"` // idle | queued | running | success | error
	StartedAt  int64  `json:"startedAt,omitempty"`
	FinishedAt int64  `json:"finishedAt,omitempty"`
	Message    string `json:"message,omitempty"`
}

var (
	latestVerMu    sync.RWMutex
	latestVerCache string
	latestVerAt    time.Time
)

func (s *Server) isUpdaterAgentOnline(heartbeatPath string) bool {
	info, err := os.Stat(heartbeatPath)
	if err != nil {
		return false
	}
	return time.Since(info.ModTime()) <= 90*time.Second
}

func (s *Server) readUpdateStatus(statusPath string) systemUpdateStatus {
	st := systemUpdateStatus{State: "idle"}
	raw, err := os.ReadFile(statusPath)
	if err != nil {
		return st
	}
	_ = json.Unmarshal(raw, &st)
	if st.State == "" {
		st.State = "idle"
	}
	return st
}

// fetchLatestReleaseTag queries GitHub releases/latest redirect (zero API rate limit) with 5-min cache.
func fetchLatestReleaseTag() string {
	latestVerMu.RLock()
	if latestVerCache != "" && time.Since(latestVerAt) < 5*time.Minute {
		v := latestVerCache
		latestVerMu.RUnlock()
		return v
	}
	latestVerMu.RUnlock()

	client := &http.Client{
		Timeout: 6 * time.Second,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
	req, err := http.NewRequest(http.MethodGet, "https://github.com/666zhaobo666/GlobalMeow/releases/latest", nil)
	if err != nil {
		return latestVerCache
	}
	req.Header.Set("User-Agent", "GlobalMeow-Server")
	resp, err := client.Do(req)
	if err != nil {
		return latestVerCache
	}
	defer resp.Body.Close()

	loc := resp.Header.Get("Location")
	const marker = "/releases/tag/"
	if idx := strings.Index(loc, marker); idx >= 0 {
		tag := loc[idx+len(marker):]
		for _, sep := range []string{"?", "#", "/"} {
			if sIdx := strings.Index(tag, sep); sIdx >= 0 {
				tag = tag[:sIdx]
			}
		}
		tag = strings.TrimSpace(tag)
		if tag != "" {
			latestVerMu.Lock()
			latestVerCache = tag
			latestVerAt = time.Now()
			latestVerMu.Unlock()
			return tag
		}
	}
	return latestVerCache
}

func (s *Server) handleAdminSystemUpdateStatus(w http.ResponseWriter, r *http.Request) {
	_, statusPath, logPath, heartbeatPath := s.updaterPaths()
	online := s.isUpdaterAgentOnline(heartbeatPath)
	st := s.readUpdateStatus(statusPath)

	logText := ""
	if raw, err := os.ReadFile(logPath); err == nil {
		const maxTail = 16 * 1024
		if len(raw) > maxTail {
			raw = raw[len(raw)-maxTail:]
		}
		logText = string(raw)
	}

	curVer := readCurrentServerVersion()
	latestVer := fetchLatestReleaseTag()
	hasUpdate := latestVer != "" && curVer != "" && curVer != "dev" && latestVer != curVer

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":             true,
		"version":        curVer,
		"currentVersion": curVer,
		"latestVersion":  latestVer,
		"hasUpdate":      hasUpdate,
		"agentOnline":    online,
		"state":          st.State,
		"startedAt":      st.StartedAt,
		"finishedAt":     st.FinishedAt,
		"message":        st.Message,
		"status":         st,
		"log":            logText,
	})
}

func (s *Server) handleAdminSystemUpdateTrigger(w http.ResponseWriter, r *http.Request) {
	triggerPath, statusPath, logPath, heartbeatPath := s.updaterPaths()
	if !s.isUpdaterAgentOnline(heartbeatPath) {
		writeErr(w, http.StatusBadRequest, "UPDATER_OFFLINE", "宿主机升级 Agent 未在线，请先在服务器项目目录执行一次：sudo bash deploy/install-updater.sh")
		return
	}

	cur := s.readUpdateStatus(statusPath)
	now := time.Now().UnixMilli()
	if (cur.State == "queued" || cur.State == "running") && now-cur.StartedAt < 10*60*1000 {
		writeErr(w, http.StatusConflict, "UPDATE_IN_PROGRESS", "当前已有更新任务正在执行，请稍候查看日志")
		return
	}

	st := systemUpdateStatus{
		State:     "queued",
		StartedAt: now,
		Message:   "已发送更新指令，正在等待宿主机守护进程开始拉取与构建...",
	}
	b, _ := json.Marshal(st)
	_ = os.WriteFile(statusPath, b, 0o644)
	_ = os.WriteFile(logPath, []byte("[GlobalMeow] 已触发服务端一键更新，等待宿主机 Agent 接管...\n"), 0o644)

	triggerPayload, _ := json.Marshal(map[string]any{
		"requestedAt": now,
		"requestedBy": currentUserID(r),
	})
	if err := os.WriteFile(triggerPath, triggerPayload, 0o644); err != nil {
		writeErr(w, http.StatusInternalServerError, "IO_ERROR", "写入升级指令失败: "+err.Error())
		return
	}

	s.Store.WriteAudit(currentUserID(r), "system_update_trigger", "", map[string]any{}, r.RemoteAddr)
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":     true,
		"state":  "queued",
		"status": st,
	})
}
