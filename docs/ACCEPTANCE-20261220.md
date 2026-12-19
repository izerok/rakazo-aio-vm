# Rakazo VM/AIO 验收包（2026-12-20）

派单：VM qcow2 首启自装 + Docker AIO 评估/一键包 + 冒烟建 bot 发任务 + 视觉核验。
基线：elie222/rakazo v0.36.0（2026-12-19，12,141★，Apache-2.0）。

## 交付

公开仓 https://github.com/izerok/rakazo-aio-vm（main），Release `v0.36.0-1`（prerelease）含 qcow2+SHA256+引导图。
qcow2 直链：https://github.com/izerok/rakazo-aio-vm/releases/download/v0.36.0-1/rakazo-v0.36.0-ubuntu2404.qcow2
AIO 镜像：`ghcr.io/izerok/rakazo-aio:v0.36.0`（=latest，amd64+arm64，匿名可拉）
digest `sha256:627366658692ec38efec4753c4f5833170155ad3ae10cd27acd696ca53c9b244`。

1. **Docker 一键包（推荐）** `compose/`：上游 standalone 原样 vendored（1330 行）+ 钉版 .env.example
   + start/stop/backup 脚本。明示多容器（5 常驻+3 一次性），默认绑 127.0.0.1:5173。
2. **AIO 单容器（实验）** `aio/`：DinD（docker:27-dind 内嵌 dockerd 跑官方栈），
   compose.aio.yml 一键起。⚠️ privileged 等同宿主 root，只尝鲜。
   评估结论：非 privileged 真单容器不成立——bot 桌面是 supervisor 经 docker.sock
   起的 sibling 容器；DinD 是唯一字面单容器，权限面反而更大，故不作推荐。
3. **VM qcow2** `vm/` + Release 产物：Ubuntu 24.04 cloud 基镜像（SHA256 校验）扩 40G，
   virt-customize 烤入 cloud-init seed（rakazo/rakazo 首登改密）+ firstboot 服务
   （装 Docker 官方源→按局域网 IP 写 .env→起栈→motd 写地址）+ rakazo-status/set-address。
   镜像无预装 Docker/镜像/密钥，首启联网 5–30 分钟。导入指南 vm/README-VM.md（PVE/fnOS）。
   qcow2 583MB，SHA256 `2d74124a53d299c4a8bf87af347e4af1251376a194f6e815d560e9c5fcdf6e1e`。

## 证据分级

| 项 | 结果 | 级别 |
|---|---|---|
| 官方形态核查（standalone/cloud-init/镜像 tag） | 5 常驻+3 一次性、3 GHCR 镜像 v0.36.0 多架构存在 | 实查（gh api+manifest） |
| 镜像体积 | app 0.45GB / computer 0.77GB 压缩层；拉取后 2.28/1.98GB | 实测（manifest+podman pull） |
| compose config 渲染 | compose 版 + AIO 版均 `-q` 通过，服务表 9 个 | 实测（Compose v5.8.1） |
| 脚本语法 | bash -n / sh -n / YAML 解析全过 | 实测 |
| qcow2 构建 | qemu-img check 无错、40G 虚拟/583MB 实际；virt-ls 核验 compose+seed 在镜像内、datasource 配置正确；ssh hostkey/machine-id 已清 | 实测 |
| 引导图视觉核验 | docs/setup-guide.png 1280×860 真渲染目检：三卡无重叠裁切、文字可读、无 emoji | 实测（目检） |
| 整栈起机冒烟（compose） | CI run 50516457708 success：web 200、首屏截图目检（注册页正常）、/ready 200、注册→建 bot→发任务无模型 400 正确拒绝，断言链全过 | 实测（GitHub Actions） |
| AIO 起机冒烟 | CI run 50517971195 success：DinD 内层全栈 web 200、注册→建 bot→400 断言全过（首轮 cgroup threaded mode 失败，改走官方 dockerd-entrypoint 后修复） | 实测（GitHub Actions） |
| VM 开机首装 | CI run 50516791040 success（7m06s）：KVM 真启动 qcow2，首启自装 Docker+拉镜像到 web 就绪，截图证据在 artifact | 实测（GitHub Actions） |
| 建 bot 发任务（真模型） | 无模型 key 时 400 正确拒绝已实测；真跑通需模型 key，未验 | 部分实测 |

## 待用户/项目经理

- 在 fnOS/PVE 任选一台真机：compose 版 `./start.sh` 或导入 qcow2，注册+连模型+建 bot 发真任务，
  回报截图后才算好用确认（当前好用 0；CI 已验到无模型 400 为止）。
