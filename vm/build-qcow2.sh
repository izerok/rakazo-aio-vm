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
curl -fsSL --retry 3 -o "$WORK/$BASE_IMG" "$BASE_URL/$BASE_IMG"
curl -fsSL --retry 3 -o "$WORK/SHA256SUMS" "$BASE_URL/SHA256SUMS"
(cd "$WORK" && grep " \*$BASE_IMG\$" SHA256SUMS | sha256sum -c -)

cp "$WORK/$BASE_IMG" "$OUT"
qemu-img resize "$OUT" "$DISK_SIZE"

echo "烤入首启自装（virt-customize，不开机）…"
virt-customize -a "$OUT" \
  --mkdir /opt/rakazo --mkdir /var/lib/rakazo --mkdir /var/lib/cloud/seed/nocloud \
  --upload ../compose/docker-compose.yml:/opt/rakazo/docker-compose.yml \
  --upload rakazo-firstboot.sh:/usr/local/sbin/rakazo-firstboot \
  --upload rakazo-status:/usr/local/bin/rakazo-status \
  --upload rakazo-set-address:/usr/local/bin/rakazo-set-address \
  --upload rakazo-firstboot.service:/etc/systemd/system/rakazo-firstboot.service \
  --upload rakazo.service:/etc/systemd/system/rakazo.service \
  --upload seed/user-data.yaml:/var/lib/cloud/seed/nocloud/user-data \
  --upload seed/meta-data.yaml:/var/lib/cloud/seed/nocloud/meta-data \
  --chmod 0755:/usr/local/sbin/rakazo-firstboot \
  --chmod 0755:/usr/local/bin/rakazo-status \
  --chmod 0755:/usr/local/bin/rakazo-set-address \
  --run-command 'printf "datasource_list: [ NoCloud, None ]\n" > /etc/cloud/cloud.cfg.d/99-rakazo.cfg' \
  --run-command 'systemctl enable rakazo-firstboot.service rakazo.service ssh || true' \
  --run-command 'printf "Rakazo VM 首装中…登录后跑 rakazo-status 看进度\n" > /etc/motd'

# 清掉构建机痕迹：SSH host key/machine-id 首启再生，避免所有副本同 key
virt-sysprep -a "$OUT" --operations ssh-hostkeys,machine-id,cloud-init,tmp-files,logfiles || \
  virt-sysprep -a "$OUT" --operations ssh-hostkeys,machine-id || true
# sysprep 的 cloud-init 清理可能动 seed，复查关键文件还在（不在就重烤 seed）
if ! virt-ls -a "$OUT" /var/lib/cloud/seed/nocloud/ 2>/dev/null | grep -q user-data; then
  echo "seed 被 sysprep 清掉，重烤…"
  virt-customize -a "$OUT" \
    --mkdir /var/lib/cloud/seed/nocloud \
    --upload seed/user-data.yaml:/var/lib/cloud/seed/nocloud/user-data \
    --upload seed/meta-data.yaml:/var/lib/cloud/seed/nocloud/meta-data
fi

qemu-img check "$OUT"
qemu-img info "$OUT"
sha256sum "$OUT" | tee "$OUT.sha256"
echo "✅ $OUT（规格建议 4 vCPU / 8GB / 桥接网卡；导入见 README-VM.md）"
