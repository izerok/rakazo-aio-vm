# Rakazo 一键包：Docker compose 版 + AIO 实验版 + VM qcow2 版

把 [Rakazo](https://github.com/elie222/rakazo)（Apache-2.0，钉版 **v0.36.0**，2026-12-19）做成三种一键形态。
官方只有多服务 Compose 栈（5 常驻：postgres/supervisor/api/worker/web + 一次性 migrate/secrets/data-init，
3 个 GHCR 镜像 app/computer/updater），无官方/第三方单容器 AIO、无 VM 镜像——本包补这三格。

## 选哪种

| 形态 | 路径 | 适合 | 代价 |
|---|---|---|---|
| **单文件 compose（推荐）** | 根目录 `docker-compose.yml` | 已有 Docker 的机器，一个文件不要 .env | 多容器，明示不装单容器；supervisor 持 docker.sock（官方设计） |
| Docker 一键包（带脚本） | `compose/` | 想要 start/stop/backup 脚本 | 同上，配置在 `.env` |
| VM qcow2 | `vm/` | PVE/飞牛/群晖虚拟机导入即用 | 首启装 Docker+拉镜像 5–30 分钟；占 4C/8G/40G |
| AIO 单容器（实验） | `aio/` | 尝鲜演示 | **--privileged，等同宿主 root**，内嵌 dockerd；勿长期/勿公网 |

## 为什么没有「真单容器」

Rakazo 的 bot 桌面是 supervisor 通过宿主 `/var/run/docker.sock` 起的 sibling 容器。
不给 docker.sock 就没有本地桌面；给 sock 的单容器控制面也仍是「1+N 容器」。
唯一字面单容器是 DinD（容器里跑 dockerd 再起全栈），即 `aio/` 实验版——
privileged 权限面比 compose 版更大、升级/备份更绕，所以只作实验，推荐 compose 或 VM。

## 快速开始（单文件 compose，不要 .env）

```bash
mkdir rakazo && cd rakazo
curl -O https://raw.githubusercontent.com/izerok/rakazo-aio-vm/main/docker-compose.yml
docker compose up -d            # 首启拉约 1.4GB 镜像，自动生成密钥存进数据卷
# 打开 http://127.0.0.1:5173 注册首个账号 → 设置→模型 连模型 → 建 bot 发任务
```

局域网访问、预置模型 key、关注册、升级的改法全写在文件头注释里，改文件本身即可。

带脚本版：`cd compose && ./start.sh`（配置在 `.env`，另有 stop/backup 脚本）。

局域网/域名访问改 `compose/.env`（注释里有三种口径），改完重跑 `./start.sh`。
首个账号建好后把 `SIGNUPS_ENABLED=false` 关注册。停：`./stop.sh`；备份：`./backup.sh`。

私有部署更稳的首启：起栈前设 `SIGNUPS_ENABLED=false` + `RAKAZO_FIRST_ACCOUNT_SETUP=true`，
用一次性 setup link 建首账号（邮箱已验证态，server admin grant 才生效；开放注册的未验证
账号 grant 了 admin 也不生效——上游实查坑）。命令见上游 `docs/self-host-accounts.md`。

规格：官方最低 2 vCPU / 4GB（Rakazo 本体约 1GB，每个运行中的 bot 桌面最高 2GB），
建议 4 vCPU / 8GB / 40GB 磁盘。Docker Engine 26+。

## VM 版

构建：`cd vm && ./build-qcow2.sh`（或用 GitHub Actions `build-vm` 产物）。
导入 PVE/飞牛/virt-manager、首启引导、默认账号、改地址、备份升级见 [vm/README-VM.md](vm/README-VM.md)。

## AIO 实验版

```bash
cd aio && docker compose -f compose.aio.yml up -d --build
# 打开 http://127.0.0.1:5173
```

或直接拉预构建镜像 `ghcr.io/izerok/rakazo-aio:v0.36.0`（amd64+arm64）：

```bash
docker run -d --name rakazo-aio --privileged --restart unless-stopped \
  -p 127.0.0.1:5173:5173 -v rakazo-aio-docker:/var/lib/docker \
  ghcr.io/izerok/rakazo-aio:v0.36.0
```

## 升级

改钉版号（`compose/.env` 两行 / `aio/Dockerfile` ENV / VM 内 `/opt/rakazo/.env`）后重跑启动脚本。
上游近乎日更，跟版前先看 release notes；**不要**把 `ENCRYPTION_KEY` 等已生成密钥换掉
（在 `rakazo_secrets*` 卷里，丢了已存凭据解不开），升级前先 `./backup.sh`。

## 安全口径

- 默认只绑 127.0.0.1；局域网直连是明文 HTTP，仅内网试用，公网必须反代 HTTPS。
- supervisor 持 docker.sock 是官方架构，宿主上不要跑不可信容器共用同一 Docker。
- VM 默认账号 `rakazo/rakazo` 仅控制台、SSH 密码禁用、首登立即改密；不要克隆已首装的 VM 分发（密钥账号全复制）。

## 来源与许可

`compose/docker-compose.yml` 与 `aio/docker-compose.yml` 是上游 v0.36.0 的
`infra/compose/docker-compose.standalone.yml` 原样 vendored（Apache-2.0，见 NOTICE），
其余脚本为本包自写。Rakazo 本体镜像来自官方 GHCR，本包不改其代码。
