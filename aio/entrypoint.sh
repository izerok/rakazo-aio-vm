#!/bin/sh
# AIO 入口：起内层 dockerd -> 写 .env -> compose up 官方栈 -> 前台守候
set -eu
cd /opt/rakazo

# 外层 env 白名单透传进内层 .env（密钥仍由 standalone 的 secrets 服务首启生成）
: > .env
for k in RAKAZO_IMAGE_TAG RAKAZO_COMPUTER_IMAGE_TAG RAKAZO_WEB_BIND RAKAZO_WEB_PORT \
         RAKAZO_PUBLIC_URL OPENROUTER_API_KEY SIGNUPS_ENABLED RAKAZO_ALLOWED_HOSTS; do
  eval "v=\${$k:-}"
  [ -n "$v" ] && echo "$k=$v" >> .env
done
chmod 600 .env

echo "[rakazo-aio] 启动内层 dockerd…"
# 必须走官方 dockerd-entrypoint.sh：它做 cgroup v2 嵌套初始化，
# 直接跑 dockerd 时内层容器会报 cgroupv2 threaded mode 起不来（CI 实证）。
# 清掉容器重启后残留的 pid/sock，否则 dockerd 误判已有进程在跑。
rm -f /var/run/docker.pid /var/run/docker.sock
dockerd-entrypoint.sh dockerd --host=unix:///var/run/docker.sock >/var/log/dockerd.log 2>&1 &
DOCKERD_PID=$!
trap 'echo "[rakazo-aio] 停栈…"; docker compose down || true; kill $DOCKERD_PID || true' TERM INT

for i in $(seq 1 60); do
  docker info >/dev/null 2>&1 && break
  [ "$i" = 60 ] && { echo "[rakazo-aio] dockerd 起不来，日志尾部："; tail -n 50 /var/log/dockerd.log; exit 1; }
  sleep 2
done
echo "[rakazo-aio] dockerd 就绪，拉镜像起栈（首启约 1.4GB）…"
docker compose up -d

echo "[rakazo-aio] 等 web :5173 …"
for i in $(seq 1 120); do
  if wget -qO- http://127.0.0.1:5173/ >/dev/null 2>&1; then
    echo "[rakazo-aio] ✅ 就绪。宿主打开 http://127.0.0.1:5173 注册首个账号；"
    echo "[rakazo-aio]    局域网/域名访问须设 RAKAZO_PUBLIC_URL 后重建容器（见 README）"
    break
  fi
  sleep 5
done
docker compose ps || true

# 前台守候 dockerd；它挂了容器就退出，由外层 restart 策略拉起
wait $DOCKERD_PID
