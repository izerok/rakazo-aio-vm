#!/usr/bin/env bash
# 构建 Rakazo VM qcow2：Ubuntu 24.04 cloud 镜像 + 烤入首启自装（Docker+Rakazo）
# 依赖：qemu-img、virt-customize/virt-sysprep（libguestfs-tools）、curl
# 用法：./build-qcow2.sh [输出路径]   默认 ./rakazo-v0.36.0-ubuntu2404.qcow2
set -Eeuo pipefail
cd "$(dirname "$0")"
OUT=${1:-"$PWD/rakazo-v0.36.0-ubuntu2404.qcow2"}
DISK_SIZE=${DISK_SIZE:-40G}
BASE_URL="https://cloud-images.ubuntu.com/noble/current"
BASE_IMG="noble-server-cloudimg-amd64.img"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
export LIBGUESTFS_BACKEND=direct

for c in qemu-img virt-customize virt-sysprep curl sha256sum; do
  command -v "$c" >/dev/null || { echo "缺 $c（Ubuntu: sudo apt install qemu-utils libguestfs-tools）" >&2; exit 1; }
done

echo "下载基镜像 $BASE_IMG …"
if [ -n "${BASE_CACHE:-}" ] && [ -f "$BASE_CACHE" ]; then
  cp "$BASE_CACHE" "$WORK/$BASE_IMG"
else
  curl -fsSL --retry 5 --retry-all-errors -C - -o "$WORK/$BASE_IMG" "$BASE_URL/$BASE_IMG"
fi
curl -fsSL --retry 5 --retry-all-errors -o "$WORK/SHA256SUMS" "$BASE_URL/SHA256SUMS"
(cd "$WORK" && grep " \*$BASE_IMG\$" SHA256SUMS | sha256sum -c -)

cp "$WORK/$BASE_IMG" "$OUT"
qemu-img resize "$OUT" "$DISK_SIZE"
./inject.sh "$OUT"
qemu-img info "$OUT"
sha256sum "$OUT" | tee "$OUT.sha256"
echo "✅ $OUT（规格建议 4 vCPU / 8GB / 桥接网卡；导入见 README-VM.md）"
