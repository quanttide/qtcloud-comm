# qtcloud-connect provider (Go)

量潮沟通云 — 人机沟通共识引擎 API（Go 实现）。

持久层、HTTP 封装与服务骨架来自 `quanttide-core`，写入面鉴权来自 `quanttide-auth`；
本仓只保留领域模型、业务处理与集合口径。

## 项目结构

```
provider/
├── cmd/
│   └── server/            # 主服务器入口：读配置 → 建依赖 → 注册路由 → 优雅启停
│       └── main.go
├── internal/
│   ├── config/            # 环境变量集中读取
│   ├── domain/            # 领域模型
│   ├── handler/           # 路由、HTTP 处理器与鉴权入口
│   │   ├── router.go
│   │   ├── helpers.go      # 响应体形状与 requireUser
│   │   ├── messages.go
│   │   ├── consensuses.go
│   │   └── consensus_graphs.go
│   ├── storage/           # 持久层：集合口径 + quanttide-core storage 驱动
│   │   └── storage.go
│   └── version/           # 发布版本
├── data/                  # file 驱动的本地数据目录
├── go.mod
├── go.sum
└── README.md
```

## 运行

```bash
cd src/provider

# file 驱动（默认）：集合落到 data/ 下的 JSON 快照
go run cmd/server/main.go

# oss 驱动（生产）：凭证走组织统一前缀 QTCLOUD_OSS_*
QTCLOUD_CONNECT_STORE_DRIVER=oss \
QTCLOUD_CONNECT_STORE_PATH=qtcloud-connect-provider \
QTCLOUD_CONNECT_STORE_KEY=qtcloud-connect \
QTCLOUD_OSS_ACCESS_KEY_ID=... QTCLOUD_OSS_ACCESS_KEY_SECRET=... \
go run cmd/server/main.go
```

## 配置

| 变量 | 默认值 | 说明 |
|------|--------|------|
| `PORT` | `8000` | HTTP 服务端口 |
| `QTCLOUD_CONNECT_STORE_DRIVER` | `file` | 持久层驱动：`file` 或 `oss`（`s3` 视为 `oss`） |
| `QTCLOUD_CONNECT_STORE_PATH` | `data`（file） | `file` 是数据目录；`oss` 是桶名 |
| `QTCLOUD_CONNECT_STORE_KEY` | 空 | 仅 `oss`：对象键前缀 |
| `QTCLOUD_OSS_ENDPOINT` | `oss-cn-hangzhou.aliyuncs.com` | 仅 `oss`：接入点 |
| `QTCLOUD_OSS_ACCESS_KEY_ID` / `QTCLOUD_OSS_ACCESS_KEY_SECRET` | 空 | 仅 `oss`：凭证，缺失时拒绝启动 |
| `QTCLOUD_CONNECT_API_BASE_URL` | `https://api.quanttide.com` | API 网关基址，派生身份云 `<base>/qtcloud-auth` |
| `CONNECT_ALLOWED_ORIGINS` | 空 | 逗号分隔 CORS 白名单；为空时只放行 Studio 正式域名（`localhost` 恒放行） |
| `DB_PATH` | 空 | 兼容变量：取所在目录作为 `file` 驱动的数据目录 |

## 持久层

集合仍按旧快照格式落盘：一个集合一个对象（`{key}/{name}.json`，内容是整集合的
JSON 数组），读写走 `quanttide-core` 的 storage 对象面，驱动换成 `file` / `oss`
不需要迁移已有正本。

- 集合：`messages`、`consensuses`、`relations`、`consensus_relations`、
  `consensus_graphs`、`consensus_graph_nodes`、`consensus_graph_edges`、`memos`。
- 读失败一律报错，不吞成空集合；集合不存在才按空起步。

## 鉴权

- 消息的发送与读取（`GET /messages`、`GET /messages/{id}`）也要 `Authorization: Bearer <qtcloud-auth 用户凭据>`，只返回当前用户参与的消息；其余读接口公开。所有写接口一律要凭据，
  由身份云 `/userinfo` 校验（JWT 与 PAT 都覆盖）。没有关闭开关。
- 身份云基址由 `QTCLOUD_CONNECT_API_BASE_URL` 派生（`<base>/qtcloud-auth`）。
- 调用方要自备凭据：Studio 走登录页（`/oauth/token` password 模式换令牌）；
  CLI 先 `qtcloud-auth login`，令牌从身份云共享凭据文件按身份云地址取。

## API

路由、请求体、状态码与 CORS 口径见 [`docs/api-references/provider.md`](../../docs/api-references/provider.md)。

线上统一入口是 API 网关 `https://api.quanttide.com/qtcloud-connect`（只依赖网关地址，不对外使用 FC 直连）；网关路由登记在 `quanttide-platform` 的 `scripts/api-gateway/deploy.sh`，每路径每方法一条，透传 `Authorization` 与查询参数。

## 开发

```bash
# 运行测试
go test ./...

# 静态检查
go vet ./...

# 构建
go build -o qtcloud-connect-provider ./cmd/server
```
