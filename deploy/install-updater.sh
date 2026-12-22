#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DATA_DIR="${GM_DATA_DIR:-$REPO_DIR/globalmeow-data}"
SERVICE_NAME="globalmeow-updater"
SCRIPT_PATH="$REPO_DIR/deploy/globalmeow-updater.sh"

chmod +x "$SCRIPT_PATH"
mkdir -p "$DATA_DIR"

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 sudo 运行此脚本：sudo bash deploy/install-updater.sh"
  exit 1
fi

cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=GlobalMeow Server One-Click Updater Agent
After=docker.service network-online.target
Wants=docker.service network-online.target

[Service]
Type=simple
Environment=GM_REPO_DIR=${REPO_DIR}
Environment=GM_DATA_DIR=${DATA_DIR}
ExecStart=/usr/bin/env bash ${SCRIPT_PATH}
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now "${SERVICE_NAME}.service"
systemctl status "${SERVICE_NAME}.service" --no-pager || true
echo "✅ ${SERVICE_NAME} 已安装并启动！现在可以在 Admin 后台一键升级服务端。"
