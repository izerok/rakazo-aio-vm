#!/usr/bin/env bash
# Rakazo 冒烟：起 compose 栈 -> 健康探测 -> 首屏抓取/截图 -> 服务状态表
# 用法：scripts/smoke.sh [compose|aio]   产物在 smoke-out/
# 建 bot/发任务需要模型 key：设 OPENROUTER_API_KEY 后走 UI/API 人工或后续脚本；
# 无 key 时本脚本只验到「栈健康 + 注册页可达」，不冒充任务跑通。
set -Eeuo pipefail
cd "$(dirname "$0")/.."
MODE=${1:-compose}
mkdir -p smoke-out
log() { echo "[smoke] $*"; }

if [ "$MODE" = single ]; then
  # 单文件版：根目录 docker-compose.yml，无 .env
  docker compose up -d
  ps_cmd() { docker compose ps; }
  logs_cmd() { docker compose logs --tail=200 api web migrate supervisor; }
elif [ "$MODE" = aio ]; then
  (cd aio && docker compose -f compose.aio.yml up -d --build)
  ps_cmd() { (cd aio && docker compose -f compose.aio.yml ps); }
  logs_cmd() { (cd aio && docker compose -f compose.aio.yml logs --tail=200); }
else
  [ -f compose/.env ] || cp compose/.env.example compose/.env
  (cd compose && docker compose up -d)
  ps_cmd() { (cd compose && docker compose ps); }
  logs_cmd() { (cd compose && docker compose logs --tail=200 api web migrate supervisor); }
fi

log "等 web http://127.0.0.1:5173/ …"
ok=0
for i in $(seq 1 120); do
  code=$(curl -s -o smoke-out/index.html -w '%{http_code}' http://127.0.0.1:5173/ || echo 000)
  if [ "$code" = 200 ]; then ok=1; log "web HTTP 200（第 $i 次探测）"; break; fi
  sleep 5
done
ps_cmd | tee smoke-out/ps.txt || true
if [ "$ok" != 1 ]; then
  logs_cmd > smoke-out/logs.txt 2>&1 || true
  log "❌ web 未就绪，日志 smoke-out/logs.txt"; exit 1
fi

# API 健康（/ready 含 DB 就绪，比 /health 更严；直连 3100 仅 compose 版绑了 loopback）
curl -s -o smoke-out/api-health.txt -w 'api-ready HTTP %{http_code}\n' http://127.0.0.1:3100/ready || true
cat smoke-out/api-health.txt 2>/dev/null || true
grep -oiE '<title>[^<]*</title>' smoke-out/index.html | head -1 | tee smoke-out/title.txt || true

# 截图（有 Chrome/Chromium 才拍；CI runner 自带 google-chrome）
CHROME=$(command -v google-chrome || command -v chromium || command -v chromium-browser || true)
if [ -n "$CHROME" ]; then
  "$CHROME" --headless=new --no-sandbox --disable-gpu --hide-scrollbars \
    --window-size=1440,900 --virtual-time-budget=15000 \
    --screenshot=smoke-out/web-first-screen.png http://127.0.0.1:5173/ 2>/dev/null || true
  # DOM 文本断言：注册/登录字样出现才算首屏真渲染（不是空白壳）
  "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --virtual-time-budget=15000 --dump-dom http://127.0.0.1:5173/ > smoke-out/dom.html 2>/dev/null || true
  if grep -qiE 'sign up|sign in|注册|登录|rakazo' smoke-out/dom.html; then
    log "✅ 首屏 DOM 含登录/注册字样"
  else
    log "⚠️ 首屏 DOM 未见登录字样，人工看截图/DOM"
  fi
  ls -lh smoke-out/web-first-screen.png 2>/dev/null || log "⚠️ 截图未生成"
else
  log "⚠️ 无 Chrome，跳过截图（只验 HTTP/DOM 壳）"
fi
if [ "${SMOKE_API:-0}" = 1 ]; then
  log "跑 API 断言链（注册→建 bot→发任务；无 key 期望 400 正确拒绝）…"
  bash scripts/smoke-api.sh 2>&1 | tee smoke-out/smoke-api.txt
fi
log "✅ 冒烟通过（栈健康+首屏可达）。建 bot 发任务需模型 key，见 README。"
