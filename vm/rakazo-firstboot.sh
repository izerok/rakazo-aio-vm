#!/usr/bin/env bash
# Rakazo VM 首启自装：装 Docker -> 写 .env（局域网 IP）-> 起官方 standalone 栈
# 由 rakazo-firstboot.service 在首次开机时跑；成功后写标记，不再重跑。
# 进度：journalctl -u rakazo-firstboot -f ；状态：rakazo-status
set -Eeuo pipefail
exec >>/var/log/rakazo-firstboot.log 2>&1
echo "=== rakazo-firstboot $(date -Is) ==="
mkdir -p /var/lib/rakazo /opt/rakazo
echo "installing" > /var/lib/rakazo/status

# 等网络/DNS（桥接 DHCP）
for i in $(seq 1 60); do
  getent hosts download.docker.com >/dev/null 2>&1 && break
  [ "$i" = 60 ] && { echo "网络不通（查虚拟机网卡是否桥接/DHCP）"; echo "failed:network" > /var/lib/rakazo/status; exit 1; }
  sleep 5
done

if ! command -v docker >/dev/null; then
  echo "装 Docker Engine（官方 apt 源）…"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq ca-certificates curl gnupg
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  # shellcheck disable=SC1091
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -qq
  apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker

# 局域网地址写进 .env：VM 版默认局域网可达（明文 HTTP，仅内网；公网须反代 HTTPS 并改 PUBLIC_URL）
ip=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -1)
[ -n "$ip" ] || ip=$(hostname -I | awk '{print $1}')
if [ ! -f /opt/rakazo/.env ]; then
  cat > /opt/rakazo/.env <<EOF
RAKAZO_IMAGE_TAG=v0.36.0
RAKAZO_COMPUTER_IMAGE_TAG=v0.36.0
RAKAZO_WEB_BIND=0.0.0.0
RAKAZO_WEB_PORT=5173
RAKAZO_PUBLIC_URL=http://${ip}:5173
OPENROUTER_API_KEY=
SIGNUPS_ENABLED=true
EOF
  chmod 600 /opt/rakazo/.env
fi

echo "拉镜像起栈（首启约 1.4GB，视网速 5-30 分钟）…"
cd /opt/rakazo
docker compose up -d

for i in $(seq 1 120); do
  curl -fsS -o /dev/null http://127.0.0.1:5173/ 2>/dev/null && break
  [ "$i" = 120 ] && { echo "web 未就绪：docker compose -f /opt/rakazo/docker-compose.yml logs"; echo "failed:web" > /var/lib/rakazo/status; exit 1; }
  sleep 5
done

url=$(sed -n 's/^RAKAZO_PUBLIC_URL=//p' /opt/rakazo/.env)
cat > /etc/motd <<EOF
Rakazo 已就绪：${url}
  0) 控制台默认口令 rakazo/rakazo 请立即 passwd 改密（SSH 密码登录默认禁用）
  1) 浏览器打开上面地址，注册首个账号
  2) 设置→模型 连模型（OpenRouter / Claude / ChatGPT 订阅 / 本地模型）
  3) 建 bot 发任务；随后把 /opt/rakazo/.env 的 SIGNUPS_ENABLED 改 false 并 systemctl restart rakazo
  IP 变了打不开：sudo rakazo-set-address <新IP或域名>
  状态：rakazo-status   日志：journalctl -u rakazo-firstboot
EOF
echo "ready ${url}" > /var/lib/rakazo/status
touch /var/lib/rakazo/.installed
echo "✅ Rakazo 就绪：${url}"
