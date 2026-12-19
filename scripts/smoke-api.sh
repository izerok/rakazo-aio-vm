#!/usr/bin/env bash
# Rakazo API 冒烟断言链（在已起栈的机器上跑；会建一个冒烟账号+bot，勿在生产栈跑）
# 依据上游 v0.36.0 源码：注册 POST /api/auth/sign-up/email（带 Origin）、
# 建 bot POST /rpc/bots/create、发任务 POST /rpc/threads/send。
# 无模型 key 时发任务的正确终态是 400 "Connect a model to start a run."（上游有专门测试断言）；
# 设了 OPENROUTER_API_KEY 时应 200 返回 taskId/runId。
set -Eeuo pipefail
BASE=${RAKAZO_SMOKE_BASE:-http://127.0.0.1:5173}
API=${RAKAZO_SMOKE_API:-http://127.0.0.1:3100}
JAR=$(mktemp); trap 'rm -f "$JAR"' EXIT
fail() { echo "[smoke-api] ❌ $*" >&2; exit 1; }

code=$(curl -s -o /tmp/ready.json -w '%{http_code}' "$API/ready" || true)
if [ "$code" = 200 ]; then
  echo "[smoke-api] ✅ /ready 200"
else
  # AIO 版只发布 5173、api 3100 不对外，/ready 直连不到属预期，靠下面注册断言验 api
  echo "[smoke-api] ⚠️ /ready 直连 = ${code:-000}（AIO 版预期），继续注册断言"
fi

email="smoke-$(date +%s)@example.local"
code=$(curl -s -c "$JAR" -o /tmp/signup.json -w '%{http_code}' \
  -H "Origin: $BASE" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$email\",\"password\":\"smoke-pass-12345\",\"name\":\"Smoke\"}" \
  "$BASE/api/auth/sign-up/email" || true)
[ "$code" = 200 ] || fail "注册 = $code：$(head -c 300 /tmp/signup.json)"
echo "[smoke-api] ✅ 注册 $email"

code=$(curl -s -b "$JAR" -o /tmp/bot.json -w '%{http_code}' \
  -H "Origin: $BASE" -H 'Content-Type: application/json' \
  -d '{"json":{"name":"Smoke","computerMode":"team"}}' \
  "$BASE/rpc/bots/create" || true)
[ "$code" = 200 ] || fail "建 bot = $code：$(head -c 300 /tmp/bot.json)"
bot_id=$(python3 -c "import json;print(json.load(open('/tmp/bot.json'))['json']['id'])" 2>/dev/null) \
  || fail "建 bot 响应无 id：$(head -c 300 /tmp/bot.json)"
echo "[smoke-api] ✅ 建 bot id=$bot_id"

code=$(curl -s -b "$JAR" -o /tmp/send.json -w '%{http_code}' \
  -H "Origin: $BASE" -H 'Content-Type: application/json' \
  -d "{\"json\":{\"botId\":\"$bot_id\",\"text\":\"冒烟：回一句你好\",\"clientNonce\":\"smoke-1\"}}" \
  "$BASE/rpc/threads/send" || true)
if [ -n "${OPENROUTER_API_KEY:-}" ]; then
  [ "$code" = 200 ] || fail "发任务（有 key）= $code：$(head -c 300 /tmp/send.json)"
  echo "[smoke-api] ✅ 发任务 200：$(head -c 200 /tmp/send.json)"
else
  [ "$code" = 400 ] && grep -q 'Connect a model' /tmp/send.json \
    || fail "发任务（无 key）期望 400 Connect a model，实际 $code：$(head -c 300 /tmp/send.json)"
  echo "[smoke-api] ✅ 发任务无模型正确拒绝 400（连模型后应 200）"
fi
echo "[smoke-api] ✅ 断言链全过"
