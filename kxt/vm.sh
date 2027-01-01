#!/usr/bin/env bash
set -euo pipefail

BIN_NAME="${BIN_NAME:-web}"
LOG_FILE="${LOG_FILE:-./web.log}"
PID_FILE="${PID_FILE:-./web.pid}"
FORCE_DOWNLOAD="${FORCE_DOWNLOAD:-0}"

# 1. 显式导出并校验关键变量（避免缺参静默失败）
export UUID="${UUID:-8ff07af2-df4d-4148-a644-ff4c89bddc47}"
export AGENT_ENDPOINT="${AGENT_ENDPOINT:-}"
export AGENT_TOKEN="${AGENT_TOKEN:-}"
export ARGO_AUTH="${ARGO_AUTH:-}"
export ARGO_PORT="${ARGO_PORT:-8001}"
export WSPATH="${WSPATH:-vmess}"
export EDGE_IP_VERSION="${EDGE_IP_VERSION:-0}"
export DEBUG="${DEBUG:-false}"

for req in UUID AGENT_ENDPOINT AGENT_TOKEN ARGO_AUTH ARGO_PORT; do
  if [ -z "${!req}" ]; then
    echo "缺少必要环境变量: $req" >&2
    exit 1
  fi
done

# 2. 按架构选择下载地址
case "$(uname -m)" in
  x86_64|amd64|x64)
    DOWNLOAD_URL="https://github.com/jpus/test/releases/download/kxt/amd"
    ;;
  aarch64|arm64)
    DOWNLOAD_URL="https://github.com/jpus/test/releases/download/kxt/arm"
    ;;
  *)
    echo "不支持的架构: $(uname -m)" >&2
    exit 1
    ;;
esac

# 3. 原子下载 + 大小/非空校验（支持强制覆盖）
download_bin() {
  local tmp_file="${BIN_NAME}.tmp.$$"
  curl -fsSL --retry 3 --retry-delay 2 "$DOWNLOAD_URL" -o "$tmp_file"
  if [ ! -s "$tmp_file" ]; then
    rm -f "$tmp_file"
    echo "下载文件为空" >&2
    exit 1
  fi
  chmod +x "$tmp_file"
  mv -f "$tmp_file" "$BIN_NAME"
}

if [ "$FORCE_DOWNLOAD" = "1" ] || [ ! -s "$BIN_NAME" ]; then
  download_bin
else
  chmod +x "$BIN_NAME"
fi

# 4. 避免重复拉起旧进程
if [ -f "$PID_FILE" ]; then
  old_pid="$(cat "$PID_FILE" 2>/dev/null || true)"
  if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
    kill "$old_pid" 2>/dev/null || true
    sleep 1
  fi
fi

# 5. 使用 setsid + env 脱离终端并保留环境变量
if command -v setsid >/dev/null 2>&1; then
  setsid env \
    UUID="$UUID" \
    AGENT_ENDPOINT="$AGENT_ENDPOINT" \
    AGENT_TOKEN="$AGENT_TOKEN" \
    ARGO_AUTH="$ARGO_AUTH" \
    ARGO_PORT="$ARGO_PORT" \
    WSPATH="$WSPATH" \
    EDGE_IP_VERSION="$EDGE_IP_VERSION" \
    DEBUG="$DEBUG" \
    "./$BIN_NAME" >>"$LOG_FILE" 2>&1 < /dev/null &
else
  nohup env \
    UUID="$UUID" \
    AGENT_ENDPOINT="$AGENT_ENDPOINT" \
    AGENT_TOKEN="$AGENT_TOKEN" \
    ARGO_AUTH="$ARGO_AUTH" \
    ARGO_PORT="$ARGO_PORT" \
    WSPATH="$WSPATH" \
    EDGE_IP_VERSION="$EDGE_IP_VERSION" \
    DEBUG="$DEBUG" \
    "./$BIN_NAME" >>"$LOG_FILE" 2>&1 < /dev/null &
fi

NEW_PID=$!
echo "$NEW_PID" > "$PID_FILE"
sleep 2

if ! kill -0 "$NEW_PID" 2>/dev/null; then
  echo "启动失败，最近日志：" >&2
  tail -n 30 "$LOG_FILE" >&2 || true
  exit 1
fi

echo "启动成功，PID=$NEW_PID，日志=$LOG_FILE"