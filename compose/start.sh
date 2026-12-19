#!/usr/bin/env bash
# Rakazo 一键启动（多容器 compose 版，推荐路线）
set -Eeuo pipefail
cd "$(dirname "$0")"

fail() { echo "启动失败：$*" >&2; exit 1; }

command -v docker >/dev/null || fail "没装 Docker。Linux: curl -fsSL https://get.docker.com | sudo sh"
docker compose version >/dev/null 2>&1 || fail "缺 Compose 插件（需要 Docker Engine 26+ 带 compose plugin）"
ver=$(docker version --format '{{.Server.Version}}' 2>/dev/null || echo 0)
major=${ver%%.*}
[ "${major:-0}" -ge 26 ] 2>/dev/null || echo "警告：Docker Engine $ver < 26，bot 桌面卷子路径需要 26+，可能起不来" >&2

[ -f .env ] || { cp .env.example .env; echo "已生成 .env（默认仅本机访问，局域网/域名改法见 .env 注释）"; }

# shellcheck disable=SC1091
set -a; . ./.env; set +a
port=${RAKAZO_WEB_PORT:-5173}

echo "拉镜像并启动（首启要拉 app+computer+postgres 约 1.4GB，耐心等）…"
docker compose up -d

echo "等 web 就绪（http://127.0.0.1:${port}）…"
for i in $(seq 1 90); do
  if curl -fsS -o /dev/null "http://127.0.0.1:${port}/" 2>/dev/null; then
    echo
    echo "✅ Rakazo 已就绪：http://127.0.0.1:${port}"
    [ -n "${RAKAZO_PUBLIC_URL:-}" ] && echo "   对外地址：${RAKAZO_PUBLIC_URL}"
    echo "下一步：1) 打开上面地址注册首个账号  2) 设置→模型 连模型（或已填 OPENROUTER_API_KEY 跳过）"
    echo "        3) 建 bot 发任务试桌面  4) 把 .env 里 SIGNUPS_ENABLED 改 false 后重跑本脚本关注册"
    echo "⚠️ 密钥在 docker 卷 rakazo_secrets* 里自动生成，备份用 ./backup.sh，丢了已存凭据解不开"
    docker compose ps --format 'table {{.Service}}\t{{.Status}}' 2>/dev/null || docker compose ps
    exit 0
  fi
  sleep 5
done
echo "90 次探测还没就绪，看日志：docker compose logs --tail=100 api web migrate" >&2
docker compose ps || true
exit 1
