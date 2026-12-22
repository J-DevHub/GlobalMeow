#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${GM_REPO_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
DATA_DIR="${GM_DATA_DIR:-$REPO_DIR/globalmeow-data}"
TRIGGER_FILE="$DATA_DIR/.update-trigger"
STATUS_FILE="$DATA_DIR/.update-status.json"
LOG_FILE="$DATA_DIR/.update.log"
HEARTBEAT_FILE="$DATA_DIR/.updater-heartbeat"

mkdir -p "$DATA_DIR"
touch "$LOG_FILE"
chmod 644 "$LOG_FILE" 2>/dev/null || true

write_status() {
  local state="$1"
  local started="$2"
  local finished="$3"
  local msg="$4"
  cat > "$STATUS_FILE" <<EOF
{"state":"$state","startedAt":$started,"finishedAt":$finished,"message":"$msg"}
EOF
  chmod 644 "$STATUS_FILE" 2>/dev/null || true
}

echo "[globalmeow-updater] watching $DATA_DIR for repo $REPO_DIR"

while true; do
  touch "$HEARTBEAT_FILE"
  chmod 644 "$HEARTBEAT_FILE" 2>/dev/null || true

  if [ -f "$TRIGGER_FILE" ]; then
    rm -f "$TRIGGER_FILE"
    STARTED_MS=$(( $(date +%s) * 1000 ))
    write_status "running" "$STARTED_MS" 0 "正在拉取最新代码并重建 Docker 容器..."

    {
      echo "=========================================="
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] 开始执行 GlobalMeow 服务端更新"
      echo "项目目录: $REPO_DIR"
      echo "=========================================="
    } >> "$LOG_FILE"

    if (
      cd "$REPO_DIR"
      git config --global --add safe.directory "$REPO_DIR" 2>/dev/null || true
      echo "[1/2] 正在执行 git pull origin main ..."
      git pull origin main
      echo "[2/2] 正在执行 docker compose up -d --build ..."
      docker compose up -d --build
    ) >> "$LOG_FILE" 2>&1; then
      FINISHED_MS=$(( $(date +%s) * 1000 ))
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] 更新成功，服务已重新启动！" >> "$LOG_FILE"
      write_status "success" "$STARTED_MS" "$FINISHED_MS" "更新成功！服务端已切换至最新版本。"
    else
      FINISHED_MS=$(( $(date +%s) * 1000 ))
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] 更新失败，请检查上方错误日志。" >> "$LOG_FILE"
      write_status "error" "$STARTED_MS" "$FINISHED_MS" "更新失败，请查看构建日志。"
    fi
  fi

  sleep 2
done
