#!/usr/bin/env bash
set -euo pipefail

# English-learn Personal Cloud Service installer / upgrader for Ubuntu 24.04/26.04.
# Installs to /opt/english-learn-cloud using a local Python venv + systemd.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
INSTALL_DIR="/opt/english-learn-cloud"
SERVICE_NAME="english-learn-cloud.service"
PORT="${ENGLISH_LEARN_CLOUD_PORT:-8765}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "请使用 root 权限运行：sudo bash $0" >&2
  exit 1
fi

echo "==> 1/5 检查 Python 虚拟环境依赖..."
if ! python3 -c "import venv, ensurepip" >/dev/null 2>&1; then
  apt-get update -qq
  apt-get install -y python3-venv python3-pip
fi

echo "==> 2/5 同步服务端代码至 ${INSTALL_DIR}..."
mkdir -p "${INSTALL_DIR}/data"
rm -rf "${INSTALL_DIR}/server" "${INSTALL_DIR}/static" "${INSTALL_DIR}/deploy"
cp -r "${SRC_DIR}/server" "${INSTALL_DIR}/server"
cp -r "${SRC_DIR}/static" "${INSTALL_DIR}/static"
cp -r "${SRC_DIR}/deploy" "${INSTALL_DIR}/deploy"
cp "${SRC_DIR}/main.py" "${INSTALL_DIR}/main.py"
cp "${SRC_DIR}/requirements.txt" "${INSTALL_DIR}/requirements.txt"

echo "==> 3/5 创建虚拟环境并安装依赖..."
if [[ ! -x "${INSTALL_DIR}/.venv/bin/pip" ]]; then
  rm -rf "${INSTALL_DIR}/.venv"
  python3 -m venv "${INSTALL_DIR}/.venv"
fi
"${INSTALL_DIR}/.venv/bin/pip" install --upgrade pip -i https://mirrors.aliyun.com/pypi/simple/ >/dev/null 2>&1 || true
"${INSTALL_DIR}/.venv/bin/pip" install -r "${INSTALL_DIR}/requirements.txt" -i https://mirrors.aliyun.com/pypi/simple/ \
  || "${INSTALL_DIR}/.venv/bin/pip" install -r "${INSTALL_DIR}/requirements.txt"

echo "==> 4/5 初始化配置文件 ${INSTALL_DIR}/.env..."
CREATED_TOKEN=0
if [[ ! -f "${INSTALL_DIR}/.env" ]]; then
  GENERATED_TOKEN="$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
  cat > "${INSTALL_DIR}/.env" <<EOF
ENGLISH_LEARN_CLOUD_TOKEN=${GENERATED_TOKEN}
ENGLISH_LEARN_CLOUD_DATA_DIR=${INSTALL_DIR}/data
ENGLISH_LEARN_CLOUD_HOST=0.0.0.0
ENGLISH_LEARN_CLOUD_PORT=${PORT}
ENGLISH_LEARN_CLOUD_MAX_BACKUPS=10
EOF
  chmod 600 "${INSTALL_DIR}/.env"
  CREATED_TOKEN=1
fi

echo "==> 5/5 注册并启动 systemd 服务..."
cp "${INSTALL_DIR}/deploy/${SERVICE_NAME}" "/etc/systemd/system/${SERVICE_NAME}"
systemctl daemon-reload
systemctl enable "${SERVICE_NAME}"
systemctl restart "${SERVICE_NAME}"

sleep 2
if curl -fsS "http://127.0.0.1:${PORT}/api/health" >/dev/null 2>&1; then
  echo ""
  echo "=========================================="
  echo "English-learn 云端服务部署成功！"
  echo "本地健康检查：OK (端口 ${PORT})"
  echo "查看服务状态：systemctl status ${SERVICE_NAME}"
  echo "查看实时日志：journalctl -u ${SERVICE_NAME} -f"
  if [[ "${CREATED_TOKEN}" -eq 1 ]]; then
    echo ""
    echo "【重要】你的个人访问密钥（已保存在 ${INSTALL_DIR}/.env）："
    grep '^ENGLISH_LEARN_CLOUD_TOKEN=' "${INSTALL_DIR}/.env" | cut -d= -f2-
  else
    echo ""
    echo "沿用了已有密钥（如需查看：cat ${INSTALL_DIR}/.env）"
  fi
  echo "=========================================="
else
  echo "服务健康检查未通过，请查看日志：journalctl -u ${SERVICE_NAME} -n 50" >&2
  exit 1
fi
