#!/usr/bin/env bash
set -euo pipefail

# 检查是否为 root 下运行
[[ $EUID -ne 0 ]] && echo "请在 root 用户下运行脚本" && exit 1

BIN_PATH="/root/web"
ENV_FILE="/etc/default/web.env"

# 获取终端直接传入或环境变量中的变量，若未传则按需设置默认值
UUID="${UUID:-8ff07af2-df4d-4148-a644-ff4c89bddc47}"
AGENT_ENDPOINT="${AGENT_ENDPOINT:-}"
AGENT_TOKEN="${AGENT_TOKEN:-}"
ARGO_AUTH="${ARGO_AUTH:-}"
ARGO_PORT="${ARGO_PORT:-8001}"
WSPATH="${WSPATH:-vmess}"          # vmess or vless 默认 vmess
EDGE_IP_VERSION="${EDGE_IP_VERSION:-0}" # 0: 自动, 4: IPv4, 6: IPv6 默认 0
DEBUG="${DEBUG:-false}"

for req in UUID AGENT_ENDPOINT AGENT_TOKEN ARGO_AUTH ARGO_PORT; do
    if [ -z "${!req}" ]; then
        echo "缺少必要环境变量: $req" >&2
        exit 1
    fi
done

install_dependencies() {
    if [ -f /etc/alpine-release ]; then
        echo "检测到 Alpine 系统，正在安装依赖..."
        apk update && apk add --no-cache bash openrc curl ca-certificates openssl unzip
    elif [ -f /etc/debian_version ] || command -v apt >/dev/null 2>&1; then
        echo "检测到 Debian/Ubuntu 系统，正在安装依赖..."
        DEBIAN_FRONTEND=noninteractive apt update -y
        DEBIAN_FRONTEND=noninteractive apt install -y wget curl ca-certificates
    else
        echo "未识别的系统类型！" >&2
        exit 1
    fi
}

install_dependencies

ARCH=$(uname -m)
case "$ARCH" in
    arm|arm64|aarch64)
        DOWNLOAD_URL="https://github.com/jpus/test/releases/download/kxt/arm"
        ;;
    amd64|x86_64|x86)
        DOWNLOAD_URL="https://github.com/jpus/test/releases/download/kxt/amd"
        ;;
    *)
        echo "Unsupported architecture: $ARCH" >&2
        exit 1
        ;;
esac

download_file() {
    local url="$1"
    local target="$2"
    local tmp_file="${target}.tmp.$$"

    mkdir -p "$(dirname "$target")"

    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 --retry-delay 2 -sS -o "$tmp_file" "$url"
        echo "Downloaded $target by curl"
    elif command -v wget >/dev/null 2>&1; then
        wget --tries=3 --waitretry=2 -q -O "$tmp_file" "$url"
        echo "Downloaded $target by wget"
    else
        echo "Neither curl nor wget is available for downloading" >&2
        exit 1
    fi

    if [ ! -s "$tmp_file" ]; then
        rm -f "$tmp_file"
        echo "下载文件为空: $url" >&2
        exit 1
    fi

    chmod +x "$tmp_file"
    mv -f "$tmp_file" "$target"
}

download_file "$DOWNLOAD_URL" "$BIN_PATH"

# 写入受控环境变量文件，避免引号/长 token 在 unit 或脚本中反复转义
write_env_file() {
    mkdir -p "$(dirname "$ENV_FILE")"
    cat > "$ENV_FILE" << EOF
UUID=${UUID}
AGENT_ENDPOINT=${AGENT_ENDPOINT}
AGENT_TOKEN=${AGENT_TOKEN}
ARGO_AUTH=${ARGO_AUTH}
ARGO_PORT=${ARGO_PORT}
WSPATH=${WSPATH}
EDGE_IP_VERSION=${EDGE_IP_VERSION}
DEBUG=${DEBUG}
EOF
    chmod 600 "$ENV_FILE"
}

write_env_file

# Debian / Ubuntu 守护进程 (Systemd)
main_systemd_services() {
    cat > /etc/systemd/system/web.service << EOF
[Unit]
Description=My Web
After=network-online.target
Wants=network-online.target
ConditionFileIsExecutable=${BIN_PATH}

[Service]
Type=simple
NoNewPrivileges=yes
TimeoutStartSec=0
EnvironmentFile=${ENV_FILE}
ExecStart=${BIN_PATH}
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable web
    systemctl restart web
}

# Alpine 守护进程 (OpenRC)
alpine_openrc_services() {
    cat > /etc/init.d/web << EOF
#!/sbin/openrc-run

description="web service"
pidfile="/run/web.pid"
env_file="${ENV_FILE}"
bin_path="${BIN_PATH}"

depend() {
    need net
}

start() {
    ebegin "Starting web"
    set -a
    [ -f "\$env_file" ] && . "\$env_file"
    set +a
    start-stop-daemon --start --background \
        --make-pidfile --pidfile "\$pidfile" \
        --exec /usr/bin/env -- \
        UUID="\$UUID" \
        AGENT_ENDPOINT="\$AGENT_ENDPOINT" \
        AGENT_TOKEN="\$AGENT_TOKEN" \
        ARGO_AUTH="\$ARGO_AUTH" \
        ARGO_PORT="\$ARGO_PORT" \
        WSPATH="\$WSPATH" \
        EDGE_IP_VERSION="\$EDGE_IP_VERSION" \
        DEBUG="\$DEBUG" \
        "\$bin_path"
    eend \$?
}

stop() {
    ebegin "Stopping web"
    start-stop-daemon --stop --pidfile "\$pidfile" --retry 5
    eend \$?
}
EOF

    chmod +x /etc/init.d/web
    rc-update add web default >/dev/null 2>&1
    rc-service web restart || rc-service web start
}

if command -v systemctl >/dev/null 2>&1; then
    main_systemd_services
elif command -v rc-service >/dev/null 2>&1; then
    alpine_openrc_services
else
    echo "未检测到 systemd 或 openrc" >&2
    exit 1
fi
