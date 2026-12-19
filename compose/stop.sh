#!/usr/bin/env bash
# 停 Rakazo（数据卷保留；彻底删数据：docker compose down -v，慎用）
set -Eeuo pipefail
cd "$(dirname "$0")"
docker compose down
echo "已停。数据卷还在，./start.sh 可再起。"
