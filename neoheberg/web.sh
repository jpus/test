#!/bin/bash

wget -q -O web https://github.com/jpus/test/releases/download/kxt/amd && chmod +x web

cat > /etc/systemd/system/web.service << EOF
[Unit]
Description=My Web
ConditionFileIsExecutable=/root/web

[Service]
Type=simple
NoNewPrivileges=yes
TimeoutStartSec=0
Environment="UUID=8ff07af2-df4d-4148-a644-ff4c89bddc47"
Environment="AGENT_ENDPOINT=https://komari.oklala.nyc.mn"
Environment="AGENT_TOKEN=9LYH2tW6MJuspv9iYxwAUV"
Environment="ARGO_PORT=8001"
Environment="ARGO_AUTH=eyJhIjoiYTUyYzFmMDk1MzAyNTU0YjA3NzJkNjU4ODI0MjRlMzUiLCJ0IjoiODk2MWJmOGItMGM2ZS00OThhLThhZTUtNzBiOTAxNGUyNWM5IiwicyI6Ik5qaGtZell4TURJdFpqRTVZeTAwWTJJM0xXSTBNbUl0T1RrMU1ERmlNbUU1TkRsaiJ9"
Environment="WSPATH=vmess"
Environment="EDGE_IP_VERSION=0"
Environment="DEBUG=false"

ExecStart=/root/web
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

echo "设置开机启动项"
systemctl daemon-reload
systemctl enable web
echo "启动web"
systemctl start web
exit 0
