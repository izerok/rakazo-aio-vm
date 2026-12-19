# Rakazo VM 版（qcow2）导入与首启引导

镜像：Ubuntu 24.04 cloud 基镜像（SHA256 校验）扩到 40G，烤入首启自装服务。
**镜像里没有预装 Docker、没有预拉 Rakazo 镜像、没有任何密钥**——首启联网装
Docker Engine + 拉官方镜像（约 1.4GB）+ 生成密钥起栈。所以首启需要能出网，
耗时视网速 5–30 分钟；好处是每台 VM 密钥独立、镜像小、跟版只改钉版号。

规格：**4 vCPU / 8GB 内存 / 40GB 磁盘（qcow2 已扩）/ 桥接网卡（DHCP）**。
最低 2 vCPU / 4GB（bot 桌面每个最高吃 2GB，多 bot 请加内存）。

## 导入

### Proxmox VE
```bash
qm create 900 --name rakazo --cores 4 --memory 8192 --net0 virtio,bridge=vmbr0 --ostype l26
qm importdisk 900 rakazo-v0.36.0-ubuntu2404.qcow2 local-lvm
qm set 900 --scsihw virtio-scsi-single --scsi0 local-lvm:vm-900-disk-0 --boot order=scsi0
qm start 900
```
不要给它挂 PVE cloud-init drive（镜像内置 seed，挂了可能冲突）。

### 飞牛 fnOS / 群晖 VMM / virt-manager
新建虚拟机 → 导入现有 qcow2 作系统盘 → 4 核 8G → 网卡桥接（和家里同网段）→ 开机。
飞牛选「导入虚拟机/使用已有镜像」类入口；群晖 VMM 需先把 qcow2 转 VMM 支持格式或用导入向导。

## 首启

1. 开机后**控制台**登录：`rakazo / rakazo`，立即 `passwd` 改密（密码不过期——过期强制
   改密在 VNC 控制台会陷入 PAM 循环，OutcomeGo qcow2 实证；SSH 密码登录默认禁用防扫，
   改密后想开 SSH 密码：`sudo sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config.d/*.conf; sudo systemctl restart ssh`，或加公钥到 `~/.ssh/authorized_keys`）。
2. 看进度：`rakazo-status` 或 `journalctl -u rakazo-firstboot -f`。
3. 就绪后 motd 会写地址（形如 `http://192.168.1.50:5173`），浏览器打开注册首个账号。
4. 设置→模型 连模型（OpenRouter key / Claude / ChatGPT 订阅 / 本地模型）。
5. 建 bot 发任务验证桌面；然后关注册：
   `sudo sed -i 's/SIGNUPS_ENABLED=true/SIGNUPS_ENABLED=false/' /opt/rakazo/.env && sudo systemctl restart rakazo`

给 VM 在路由器里做 DHCP 地址保留，IP 变了登录会被拒（auth origin 绑 IP）；
变了就 `sudo rakazo-set-address <新IP>`。绑域名：反代 HTTPS 到 VM:5173 后
`sudo rakazo-set-address app.example.com`。

## 日常

- 状态：`rakazo-status`；栈日志：`cd /opt/rakazo && docker compose logs -f api web`
- 重启栈：`sudo systemctl restart rakazo`；整机重启后栈自启（docker + rakazo.service）。
- 升级：改 `/opt/rakazo/.env` 两行钉版号 → `sudo systemctl restart rakazo`（自动拉新镜像）。
  升级前在 PVE/fnOS 做一次整机快照。
- 备份：整机快照最省事；或 VM 内跑 compose 版的 backup 思路备份 `rakazo_*` 卷。
- ⚠️ 不要克隆/导出**已首装**的 VM 给别人——数据库、账号、加密密钥全在里面。
  分发只用原始 qcow2。

## 故障

- 首装卡住：`cat /var/lib/rakazo/status` 看 failed 原因；网络不通先查桥接/DHCP/出网。
  修好后 `sudo systemctl restart rakazo-firstboot`（幂等，已装部分跳过）。
- 打开页面被拒/登录跳回：多半 IP 变了，`sudo rakazo-set-address <当前IP>`。
- 桌面空白：`RAKAZO_PUBLIC_URL` 与浏览器实际地址不一致，按上面改地址。
