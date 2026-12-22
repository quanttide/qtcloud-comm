# CHANGELOG

## [0.1.0-alpha.6] - 2026-12-22

### 新增

- 消息支持登录用户在平台内发送：`POST /messages` 接收 `content` 与 `recipients`，发送人由身份云 `/userinfo` 派生，正文与收件人校验后落库。
- 消息增加 `sender` 与 `recipients` 字段；`GET /messages` 与 `GET /messages/{id}` 改为登录可读，只返回当前用户发送或接收的消息；无收发人的历史消息对所有登录用户可见。
- 新增双用户读写测试：Alice 发给 Bob 的消息只有 Alice/Bob 可见，Carol 访问详情返回 404。

### 变更

- 消息从“只读公开资源”改为“登录用户的收发资源”；其余共识、备忘等读取接口仍公开。

## [0.1.0-alpha.5] - 2026-12-22

### 变更

- 版本随 Studio 消息页面发布：`GET /messages` 与 `GET /messages/{id}` 沿用现有只读行为，接口与鉴权无变更。
- `/healthz` 回读版本号同步为 `0.1.0-alpha.5`。

## [0.1.0-alpha.4] - 2026-12-21

### 变更

- 写接口统一要求身份云凭据（`Authorization: Bearer`，JWT 或 PAT），移除 `QTCLOUD_CONNECT_AUTH` 关闭开关；读接口仍公开。对齐 qtcloud-consult 的鉴权惯例：Studio 登录后带令牌，CLI 由 `CONNECT_AUTH_TOKEN` 携带。

## [0.1.0-alpha.3] - 2026-12-21

### 新增

- 按 API 文档实现备忘（Memo）数据面：`POST /memos`、`GET /memos`（`status` 过滤 + 分页）、`GET /memos/{id}`、`PUT /memos/{id}`、`POST /memos/{id}/messages`、`POST /memos/{id}/settle`、`POST /memos/{id}/archive`、`GET /memos/{id}/lineage`。
- 备忘状态机 `open → settled → archived`：来源消息只追加；同一条消息不得跨备忘重复归属；`settle` 原子创建一条已确认共识并冻结 `body` / `consensus_id` / `participants` / `settled_at` / `settled_by`；`archived` 后全部字段只读；`lineage` 返回来源消息与共识。
- 处理器按资源组拆分：共识关系独立为 `consensus_relations.go`，备忘新增 `memos.go`。

### 变更

- 分页起点收口为 `pageStart`，共识与备忘共用一套边界规则。

## [0.1.0-alpha.2] - 2026-12-21

### 变更

- 引入 `quanttide-core`：持久层改用 core 的 `storage`（`file` / `oss` 驱动，OSS 在子包里 blank import），HTTP 响应与错误体走 `httpx`，服务骨架改用 `server`（统一超时、健康检查与优雅启停），环境变量读取改用 `config`。集合仍按旧快照格式落盘（一个集合一个 `{key}/{name}.json`），已有正本无需迁移。
- 引入 `quanttide-auth`：写入面鉴权改由身份云 `/userinfo` 校验（同时覆盖 JWT 与 PAT），读接口公开。`QTCLOUD_CONNECT_AUTH` 默认 `off`（仅本地联调），生产启用后写接口需登录用户。
- `internal/store` 改名 `internal/storage`，类型与包名统一为 `Storage`（对齐 core「持久层不叫 store」的命名口径）；自写的 `backend`（`fileBackend` / `ossBackend`）删除，改由 core storage 提供驱动。
- 路由去 `/api` 前缀，与 CLI / Studio / 验收脚本的默认端点（`http://localhost:8000`）对齐。
- 新增 `internal/config`（集中读环境变量）与 `internal/version`；健康检查回 `status` / `version` / `driver` 三项。

### 破坏性变更

- 移除 `CONNECT_AUTH_TOKEN` 共享令牌。CLI 与 Studio 的服务令牌路径不再被接受；启用鉴权后应由网关携带用户凭据，CLI 接入身份云属后续项。

## [0.1.0-alpha.1] - 2026-12-14

### 变更

- 存储层按案例集口径重写：去掉 SQLite（`mattn/go-sqlite3`、cgo），改为 `Store` 接口 + `Config{Driver,Path,Key}` + 按驱动分发，`file` 给本地与 CI、`oss` 给生产；一个集合一个对象，整集合读出、整对象覆盖写，读失败一律报错不降级。
- 健康检查路径统一为 `GET /healthz`。
- 新增 `Dockerfile`（`CGO_ENABLED=0` 静态构建、非 root、`EXPOSE 8000`）、`manifests/terraform`（FC 容器 + HTTP 触发器 + 数据桶 `qtcloud-connect-provider`）与 `deploy-provider.yml`。
