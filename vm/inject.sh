#!/usr/bin/env bash
# 把首启自装烤进已有 Ubuntu cloud qcow2（build-qcow2.sh 调用，也可单独跑）
# 用法：./inject.sh <qcow2路径>
set -Eeuo pipefail
cd "$(dirname "$0")"
OUT=${1:?用法: ./inject.sh <qcow2路径>}
export LIBGUESTFS_BACKEND=direct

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
virt-sysprep -a "$OUT" --operations ssh-hostkeys,machine-id,tmp-files,logfiles,dhcp-client-state || \
  virt-sysprep -a "$OUT" --operations ssh-hostkeys,machine-id || true
# 复查 seed 还在（不在就重烤）
if ! virt-ls -a "$OUT" /var/lib/cloud/seed/nocloud/ 2>/dev/null | grep -q user-data; then
  echo "seed 被 sysprep 清掉，重烤…"
  virt-customize -a "$OUT" \
    --mkdir /var/lib/cloud/seed/nocloud \
    --upload seed/user-data.yaml:/var/lib/cloud/seed/nocloud/user-data \
    --upload seed/meta-data.yaml:/var/lib/cloud/seed/nocloud/meta-data
fi

echo "核验烤入文件："
virt-ls -a "$OUT" /opt/rakazo/ /var/lib/cloud/seed/nocloud/
virt-cat -a "$OUT" /etc/cloud/cloud.cfg.d/99-rakazo.cfg
qemu-img check "$OUT"
