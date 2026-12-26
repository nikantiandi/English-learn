#!/usr/bin/env bash
set -euo pipefail

# English-learn Multi-User Cloud Service installer / upgrader for Ubuntu 24.04/26.04.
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

echo "==> 1/5 检查 Python 虚拟环境依赖与专用运行用户..."
if ! python3 -c "import venv, ensurepip" >/dev/null 2>&1; then
  apt-get update -qq
  apt-get install -y python3-venv python3-pip
fi
if ! id -u english-learn >/dev/null 2>&1; then
  useradd --system --no-create-home --shell /usr/sbin/nologin english-learn
fi

echo "==> 2/5 同步服务端代码与公共示例至 ${INSTALL_DIR}..."
mkdir -p "${INSTALL_DIR}/data"
STAGE_DIR="$(mktemp -d "${INSTALL_DIR}/.stage.XXXXXX")"
cleanup_stage() {
  rm -rf "${STAGE_DIR}"
}
trap cleanup_stage EXIT

cp -r "${SRC_DIR}/server" "${STAGE_DIR}/server"
cp -r "${SRC_DIR}/static" "${STAGE_DIR}/static"
cp -r "${SRC_DIR}/deploy" "${STAGE_DIR}/deploy"
cp "${SRC_DIR}/main.py" "${STAGE_DIR}/main.py"
cp "${SRC_DIR}/requirements.txt" "${STAGE_DIR}/requirements.txt"
if [[ -d "${SRC_DIR}/demo" ]]; then
  cp -r "${SRC_DIR}/demo" "${STAGE_DIR}/demo"
fi

swap_dir() {
  local src="$1"
  local dst="$2"
  local backup="${dst}.old.$$"
  rm -rf "${backup}"
  if [[ -e "${dst}" ]]; then
    mv "${dst}" "${backup}"
  fi
  if mv "${src}" "${dst}"; then
    rm -rf "${backup}"
  else
    if [[ -e "${backup}" && ! -e "${dst}" ]]; then
      mv "${backup}" "${dst}"
    fi
    return 1
  fi
}

swap_dir "${STAGE_DIR}/server" "${INSTALL_DIR}/server"
swap_dir "${STAGE_DIR}/static" "${INSTALL_DIR}/static"
swap_dir "${STAGE_DIR}/deploy" "${INSTALL_DIR}/deploy"
if [[ -d "${STAGE_DIR}/demo" ]]; then
  cp -r "${STAGE_DIR}/demo" "${STAGE_DIR}/shared_demo"
  swap_dir "${STAGE_DIR}/demo" "${INSTALL_DIR}/demo"
  swap_dir "${STAGE_DIR}/shared_demo" "${INSTALL_DIR}/data/shared_demo"
fi
mv -f "${STAGE_DIR}/main.py" "${INSTALL_DIR}/main.py"
mv -f "${STAGE_DIR}/requirements.txt" "${INSTALL_DIR}/requirements.txt"
cleanup_stage
trap - EXIT

echo "==> 3/5 创建虚拟环境并安装依赖..."
if [[ ! -x "${INSTALL_DIR}/.venv/bin/pip" ]]; then
  rm -rf "${INSTALL_DIR}/.venv"
  python3 -m venv "${INSTALL_DIR}/.venv"
fi
"${INSTALL_DIR}/.venv/bin/pip" install --upgrade pip -i https://mirrors.aliyun.com/pypi/simple/ >/dev/null 2>&1 || true
"${INSTALL_DIR}/.venv/bin/pip" install -r "${INSTALL_DIR}/requirements.txt" -i https://mirrors.aliyun.com/pypi/simple/ \
  || "${INSTALL_DIR}/.venv/bin/pip" install -r "${INSTALL_DIR}/requirements.txt"

echo "==> 4/5 初始化/补全配置文件 ${INSTALL_DIR}/.env..."
ENV_FILE="${INSTALL_DIR}/.env"
GENERATED_INVITE=""
if [[ ! -f "${ENV_FILE}" ]]; then
  GENERATED_INVITE="$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')"
  cat > "${ENV_FILE}" <<EOF
ENGLISH_LEARN_CLOUD_DATA_DIR=${INSTALL_DIR}/data
ENGLISH_LEARN_CLOUD_HOST=127.0.0.1
ENGLISH_LEARN_CLOUD_PORT=${PORT}
ENGLISH_LEARN_CLOUD_TRUST_PROXY=true
ENGLISH_LEARN_CLOUD_ALLOW_REGISTER=true
ENGLISH_LEARN_CLOUD_INVITE_CODE=${GENERATED_INVITE}
ENGLISH_LEARN_CLOUD_MAX_USERS=50
ENGLISH_LEARN_CLOUD_MIN_FREE_DISK_MB=3072
ENGLISH_LEARN_CLOUD_USER_QUOTA_MB=300
ENGLISH_LEARN_CLOUD_ADMIN_QUOTA_MB=5120
ENGLISH_LEARN_CLOUD_USER_MAX_BACKUPS=3
ENGLISH_LEARN_CLOUD_ADMIN_MAX_BACKUPS=10
ENGLISH_LEARN_CLOUD_ADMIN_USERS=
EOF
  chmod 600 "${ENV_FILE}"
else
  ensure_env_key() {
    local key="$1"
    local val="$2"
    if ! grep -q "^${key}=" "${ENV_FILE}"; then
      echo "${key}=${val}" >> "${ENV_FILE}"
    fi
  }
  ensure_env_key "ENGLISH_LEARN_CLOUD_TRUST_PROXY" "false"
  ensure_env_key "ENGLISH_LEARN_CLOUD_ALLOW_REGISTER" "false"
  ensure_env_key "ENGLISH_LEARN_CLOUD_INVITE_CODE" ""
  ensure_env_key "ENGLISH_LEARN_CLOUD_MAX_USERS" "50"
  ensure_env_key "ENGLISH_LEARN_CLOUD_MIN_FREE_DISK_MB" "3072"
  ensure_env_key "ENGLISH_LEARN_CLOUD_USER_QUOTA_MB" "300"
  ensure_env_key "ENGLISH_LEARN_CLOUD_ADMIN_QUOTA_MB" "5120"
  ensure_env_key "ENGLISH_LEARN_CLOUD_USER_MAX_BACKUPS" "3"
  ensure_env_key "ENGLISH_LEARN_CLOUD_ADMIN_MAX_BACKUPS" "10"
  ensure_env_key "ENGLISH_LEARN_CLOUD_ADMIN_USERS" ""
  chmod 600 "${ENV_FILE}"
fi

chown -R root:english-learn "${INSTALL_DIR}"
chown -R english-learn:english-learn "${INSTALL_DIR}/data"
chmod 750 "${INSTALL_DIR}"
chmod 640 "${ENV_FILE}"

echo "==> 5/5 注册并启动 systemd 服务..."
cp "${INSTALL_DIR}/deploy/${SERVICE_NAME}" "/etc/systemd/system/${SERVICE_NAME}"
systemctl daemon-reload
systemctl enable "${SERVICE_NAME}"
systemctl restart "${SERVICE_NAME}"

sleep 2
if curl -fsS "http://127.0.0.1:${PORT}/api/health" >/dev/null 2>&1; then
  echo ""
  echo "=========================================="
  echo "English-learn 多用户云端服务 v2.0 部署成功！"
  echo "本地健康检查：OK (端口 ${PORT})"
  echo "查看服务状态：systemctl status ${SERVICE_NAME}"
  echo "查看实时日志：journalctl -u ${SERVICE_NAME} -f"
  echo ""
  echo "提示：首次部署默认仅监听 127.0.0.1:${PORT}，请配置 Caddy/Nginx HTTPS 反向代理对外暴露。"
  if [[ -n "${GENERATED_INVITE}" ]]; then
    echo "首次注册邀请码（请妥善保存，也可见于 ${ENV_FILE}）：${GENERATED_INVITE}"
  fi
  echo "如需迁移旧版 v1 备份/精听至你的新账号并授予管理员配额，注册后运行："
  echo "  ${INSTALL_DIR}/.venv/bin/python ${INSTALL_DIR}/deploy/migrate_v1.py --username <你的用户名> --grant-admin"
  echo "=========================================="
else
  echo "服务健康检查未通过，请查看日志：journalctl -u ${SERVICE_NAME} -n 50" >&2
  exit 1
fi
