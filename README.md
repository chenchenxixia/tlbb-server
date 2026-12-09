# 天龙八部单机服务端运行环境 Docker 镜像

这是一个 **天龙八部（TLBB）单机/局域网服务端运行环境** 镜像，基于 CentOS 7，内置：

- MySQL 5.1.73（5.1.x，RPM 安装包 + `tlbbdb.sql` / `web.sql`）
- MyODBC 3.51 / unixODBC / 32 位兼容库
- billing 登录计费程序
- 一键管理菜单 `menu.sh`：环境初始化、启动/停止、备份/还原、换端、状态检测

镜像只包含**运行环境和管理脚本**，不包含 `tlbb.tar.gz` 游戏服务端数据。你需要自己把服务端数据包放进 `/home`。

## 来源与版权（重要）

本仓库是**个人整合的 Docker 封装**，不是上游项目的官方发布，与各作者无隶属关系。

| 来源 | 用途 | 许可证 |
|---|---|---|
| [anson338/TLBB-ShellTools](https://github.com/anson338/TLBB-ShellTools) | 一键安装、删档、监听/自动备份脚本，以及 MySQL / ODBC / Config / lib 资源包 | **仓库未提供 LICENSE**，版权归原作者 anson338 |
| [liuguangw/billing_go](https://github.com/liuguangw/billing_go) | billing 登录计费程序 | **MIT**，Copyright (c) 2018 流光 |

说明：

- 本仓库在上游脚本基础上做了容器化、菜单整合、路径适配和部分逻辑修正，新增的是 Dockerfile、菜单/启动封装和文档；**上游代码及资源的版权不因整合而转移**。
- `TLBB-ShellTools` 没有 LICENSE 文件，按默认版权规则**不等于自动获得公开再分发授权**。公开分发前请先联系原作者确认；如果原作者要求，我会立即删除相关文件并下架镜像。
- `billing_go` 的 MIT 许可证全文见 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)。
- 其他组件（CentOS 7、MySQL 5.1.73、MyODBC、unixODBC）版权归各自上游。
- 本仓库**不包含**《天龙八部》游戏客户端、`tlbb.tar.gz` 游戏服务端数据或商业授权文件。

- Docker Hub：`chenchenxixi/tlbb-server:latest`
- 构建日期标签：`chenchenxixi/tlbb-server:260803`
- 基础镜像：`centos:7`（x86_64）

## 镜像里有什么

```
/
├── menu.sh                  # 根目录快捷入口，执行 /init/menu.sh
└── init/
    ├── menu.sh              # 主管理菜单
    ├── run.sh               # 非交互式启动：环境 → billing → tlbb → 游戏服
    ├── stop.sh              # 非交互式关闭
    ├── mysql/
    │   ├── import_mysql.sh  # 从 /home/mysql 还原 tlbbdb.sql + web.sql
    │   └── backup_mysql.sh  # 备份到 /home/bak
    ├── stop/
    │   └── shutdown_mysql.sh
    └── run/
        ├── init_huanjing/   # MySQL、ODBC、32 位库、配置模板
        ├── init_billing.sh  # 部署 /home/billing
        ├── init_tlbb.sh     # 解压 /home/tlbb.tar.gz 并写 IP 配置
        ├── billing/         # billing 二进制 + config.yaml
        └── config_ip/       # LoginInfo.ini / ServerInfo.ini / ShareMemInfo.ini
```

**不包含**：`tlbb.tar.gz`、客户端、补丁、真实账号数据。

MySQL 5.1.73、ODBC、32 位运行库已经在**构建镜像时预装**。`/var/lib/mysql` 默认是空的，容器首次启动时 entrypoint 只做一次数据目录初始化和 `tlbbdb/web` 导入；之后启动只启动 MySQL，不再安装 RPM、不再重复导入。

## 快速开始

### 1. 准备目录

```bash
mkdir -p data/home data/mysql
# 把 tlbb.tar.gz 放到 data/home/ 下
```

### 2. 启动菜单

```bash
docker run -it --name tlbb-server \
  --network host \
  -v "$PWD/data/home:/home" \
  -v "$PWD/data/mysql:/var/lib/mysql" \
  -e TZ=Asia/Shanghai \
  -e SERVER_IP=127.0.0.1 \
  chenchenxixi/tlbb-server:latest /init/menu.sh
```

进入菜单后选 **1. 启动服务端**，脚本会自动：

1. 启动已预装的 MySQL 5.1.73（首次启动时 entrypoint 已初始化并导入 `tlbbdb/web`）
2. 部署 `/home/billing` 并启动 billing
3. 解压 `/home/tlbb.tar.gz` 到 `/home/tlbb`
4. 按 `SERVER_IP` / `GAME_PORT` / `LOGIN_PORT` 写入服务端配置
5. 启动 ShareMemory、World、Login、Server

> 第一次启动如果 `data/mysql` 是空目录，entrypoint 会自动初始化 MySQL 并导入 SQL；如果目录里已有数据库，则直接复用，不会覆盖或重复导入。

### 3. Docker Compose 方式

```bash
docker compose run --rm tlbb
```

Compose 已配置 host 网络、`/home` 和 `/var/lib/mysql` 持久化，以及交互式 TTY。

## 菜单功能

| 选项 | 功能 |
|---|---|
| 1 | 启动服务端（环境初始化 + 数据库 + billing + 游戏服） |
| 2 | 关闭服务端（游戏进程 + billing + MySQL） |
| 3 | 备份数据库到 `/home/bak` |
| 4 | 从 `/home/mysql/tlbbdb.sql`、`web.sql` 还原数据库 |
| 5 | 一键换端（解压新的 `/home/tlbb.tar.gz`，旧目录备份到 `/home/bak`） |
| 6 | 检测 MySQL / billing / World / Login / Server 状态 |
| 0 | 退出菜单 |

也可以不走菜单，直接执行：

```bash
docker run -it --rm --network host \
  -v "$PWD/data/home:/home" \
  -v "$PWD/data/mysql:/var/lib/mysql" \
  chenchenxixi/tlbb-server:latest bash /init/run.sh
```

这条路径同样会执行环境初始化、数据库导入、billing 和 tlbb 解压，然后调用 `/home/tlbb/run.sh`。

## 端口

| 端口 | 用途 |
|---|---|
| `3731/tcp` | 游戏服（Server） |
| `7384/tcp` | 登录服（Login） |
| `3306/tcp` | MySQL |
| `12680/tcp` | billing |

推荐 `--network host`，单机使用最简单。如果使用 bridge 网络，需要映射端口并把 `SERVER_IP` 改成宿主机可达地址。

> **不要**把 `3306` 暴露到公网。MySQL root 使用默认口令，单机/内网使用即可。

## 环境变量

| 变量 | 默认值 | 说明 |
|---|---|---|
| `SERVER_IP` | `127.0.0.1` | 写入 `ServerInfo.ini` 的游戏服/登录服地址；局域网联机改成宿主机 IP |
| `GAME_PORT` | `3731` | 游戏服端口 |
| `LOGIN_PORT` | `7384` | 登录服端口 |
| `MYSQL_ROOT_PASS` | `rt123456` | MySQL root 密码，仅在 `/var/lib/mysql` 首次初始化时生效 |
| `MYSQL_TLBBDB_PASS` | `tlbb1234` | `tlbb` 数据库用户密码，首次初始化时写库；运行时也写入 billing 配置 |
| `TZ` | `Asia/Shanghai` | 时区 |

首次启动前可以覆盖默认密码：

```bash
docker run -it --name tlbb-server --network host \
  -v "$PWD/data/home:/home" -v "$PWD/data/mysql:/var/lib/mysql" \
  -e MYSQL_ROOT_PASS='your-root-pass' \
  -e MYSQL_TLBBDB_PASS='your-tlbb-pass' \
  chenchenxixi/tlbb-server:latest /init/menu.sh
```

> 数据库已经初始化后再改环境变量不会自动改库里的密码；请先在 MySQL 里改密码，并同步 `LoginInfo.ini`、`ShareMemInfo.ini` 与 `billing/config.yaml`。

## 数据持久化

| 容器路径 | 说明 |
|---|---|
| `/home` | 游戏服务端、`tlbb.tar.gz`、billing、备份、SQL 文件 |
| `/var/lib/mysql` | MySQL 数据目录（首次为空时自动初始化并导入 SQL） |

至少挂载这两个目录，否则删容器后数据会丢。使用空目录挂载时，entrypoint 会自动建库导入；使用已有数据库目录时，entrypoint 直接复用，不重复导入。

- 换端：把新的 `tlbb.tar.gz` 放到 `/home`，菜单选 5，旧 `/home/tlbb` 会自动备份到 `/home/bak/tlbb_YYYYMMDD_NN.tar.gz`。
- 备份数据库：菜单选 3，输出到 `/home/bak/tlbbdb_YYYYMMDD_NN.sql` 和 `web_...sql`。
- 还原数据库：把 `tlbbdb.sql`、`web.sql` 放到 `/home/mysql`，菜单选 4。

## 已知说明

- 基础镜像 CentOS 7 已 EOL；本项目为单机/内网运行环境，不建议直接暴露公网。
- MySQL/ODBC/32 位库已预装进镜像；首次启动仅初始化数据目录并导入 SQL，后续启动不再执行安装。
- MySQL 是 5.1.73 老版本，仅在镜像内的 CentOS 7 环境验证。
- `billing` 是第三方二进制，仓库只做原样打包，未修改其逻辑。
- 游戏服务端数据 `tlbb.tar.gz` 不随镜像分发，请使用你有权使用的版本。
- 首次安装会执行 `rpm -ivh` 和 `yum`，离线环境可能缺少 `glibc.i686` 等依赖；镜像内已带 `lib.tar.gz` / `lib32.tar.gz` 作为主要补充。
- 菜单是交互式的，必须用 `docker run -it` 或 `docker compose run`。

## 构建

```bash
git clone https://github.com/chenchenxixia/tlbb-server.git
cd tlbb-server
docker build -t tlbb-server:local .
```

## 第三方组件

- CentOS 7 base image — CentOS / GPLv2
- MySQL 5.1.73 RPM — MySQL AB / GPLv2
- MyODBC 3.51 / unixODBC — 各自许可证
- billing 二进制 — 由原服务端包提供，未在本仓库重新编译

本仓库只包含服务端运行环境与管理脚本，不包含《天龙八部》客户端或游戏服务端数据。
