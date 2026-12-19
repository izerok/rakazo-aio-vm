#!/usr/bin/env bash
# 备份 Rakazo 全部数据卷 + .env 到 ./backups/<时间戳>.tar.gz
# 恢复：停栈后把 tar 里的卷目录灌回同名卷（见 README「备份恢复」）
set -Eeuo pipefail
cd "$(dirname "$0")"
mkdir -p backups
stamp=$(date +%Y%m%d-%H%M%S)
out="backups/rakazo-${stamp}.tar.gz"
vols=$(docker volume ls --format '{{.Name}}' | grep '^rakazo_' || true)
[ -n "$vols" ] || { echo "没找到 rakazo_* 数据卷，先 ./start.sh 起一次" >&2; exit 1; }
echo "备份卷：$vols"
# 用一次性 busybox 把各卷打包；.env 一并带上（里面没有自动生成的密钥，密钥在 secrets 卷里）
args=()
for v in $vols; do args+=(-v "$v:/vols/$v:ro"); done
docker run --rm "${args[@]}" -v "$PWD/backups:/out" -v "$PWD/.env:/env-copy:ro" busybox:1 \
  sh -c "tar czf /out/rakazo-${stamp}.tar.gz -C / vols env-copy 2>/dev/null || tar czf /out/rakazo-${stamp}.tar.gz -C / vols"
ls -lh "$out"
echo "✅ $out（妥善保管：含数据库与加密密钥）"
