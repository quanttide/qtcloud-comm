# Provider API 参考

当前 Provider 是 Go 实现，持久层与 HTTP 封装来自 `quanttide-core`，写入面鉴权来自
`quanttide-auth`。服务监听 `http://localhost:8000`，接口直挂根路径，不带 `/api` 或版本前缀。
线上只通过 API 网关地址 `https://api.quanttide.com/qtcloud-connect` 访问（网关把 `/qtcloud-connect/*` 转发到 Provider 根路径，不对外依赖 FC 直连地址）；网关路由登记在 `quanttide-platform` 的 `scripts/api-gateway/deploy.sh`，每路径每方法一条，透传 `Authorization` 与查询参数 `page` / `page_size` / `status` / `direction` / `relation_type`。

## 概念

沟通云把一次沟通收敛成可追溯的共识，三个对象串成主干：

- **消息（Message）**：沟通的基本载体，进来后不可改。
- **共识（Consensus）**：团队认下的结论，可被图组织成决策网络。
- **备忘（Memo）**：一次沟通的收口记录，把「哪些人、在什么时间、基于哪些消息、认了什么」冻结成一条可被引用、可追溯的记录。

```
消息 ──→ 共识 ──→ 备忘
```

消息是原料，共识是被认下的结论，备忘是这次沟通的收口。

备忘不是文档：文档是工作域的产物，有规格、要验收；备忘是沟通域的收口记录，只有确认，没有验收。

## 实现状态

| 资源组 | 状态 |
|--------|------|
| 消息（平台内发送与读取） | 已实现 |
| 共识 | 已实现 |
| 共识关系 | 已实现 |
| 共识图 | 已实现 |
| 消息摄取（来源幂等入库） | v0.2 规划 |
| 备忘 | 已实现 |

## 运行

```bash
cd src/provider
go run cmd/server/main.go
```

运行配置（环境变量全表）见 [`src/provider/README.md`](../../src/provider/README.md#配置)。
要点：持久层由 `QTCLOUD_CONNECT_STORE_DRIVER` 选 `file` 或 `oss`；消息的发送与读取都要身份云用户凭据（`Authorization: Bearer`），其余 `GET` 接口公开，写入接口一律要凭据。

## 数据模型

### 消息 Message

消息是沟通的基本载体。平台内消息由登录用户发送给指定用户，正文写入后不可修改。

| 字段 | 类型 | 说明 |
|------|----------|------|
| `id` | string | 消息 ID |
| `content` | string | 正文，不可变，最长 4000 字符 |
| `type` | string | 生产者类型：`user` / `agent` / `system`；平台内发送固定为 `user` |
| `sender` | string | 发送人用户名，由身份云凭据派生，客户端不能自报；历史消息可能为空 |
| `recipients` | string[] | 收件人用户名；平台内发送时必填，最多 50 个；历史消息可能为空 |
| `created_at` | timestamp | 创建时间 |
| `updated_at` | timestamp\|null | 更新时间，通常为空 |

### 共识 Consensus

共识是团队成员通过讨论达成的一致决策或结论。

| 字段 | 类型 | 说明 |
|------|----------|------|
| `id` | string | 共识 ID |
| `title` | string | 标题，最长 200 字符 |
| `description` | string | 描述，最长 4000 字符 |
| `status` | string | `proposed` / `confirmed` / `deprecated` |
| `created_at` | timestamp | 创建时间 |
| `updated_at` | timestamp | 更新时间 |

状态：

| 状态 | 含义 |
|------|------|
| `proposed` | 提议中，尚未确认 |
| `confirmed` | 已确认，可作为当前团队共识 |
| `deprecated` | 已废弃，不再作为当前共识 |

已确认或已废弃的共识不能再编辑标题和描述。

### 溯源关系 Relation

溯源关系是消息与共识之间的多对多关联，用来记录一条共识由哪些消息得出。

| 字段 | 类型 | 说明 |
|------|----------|------|
| `id` | string | 关系 ID |
| `message_id` | string | 来源消息 ID |
| `consensus_id` | string | 目标共识 ID |

### 共识关系 ConsensusRelation

共识关系是共识之间的有向关系，用来构成共识图的边。关系类型是字符串，可使用「前置条件」「支持」「反对」「补充」或团队自定义语义。

| 字段 | 类型 | 说明 |
|------|----------|------|
| `id` | string | 关系 ID |
| `from` | string | 起点共识 ID |
| `to` | string | 终点共识 ID |
| `relation_type` | string | 关系类型 |

共识关系拒绝自环与成环。

### 共识图 ConsensusGraph

共识图以 DAG 组织共识节点与关系边，是共识的视图而非事实。节点位置属于图的展示布局，不改动共识本身。

| 字段 | 类型 | 说明 |
|------|----------|------|
| `id` | string | 图 ID |
| `name` | string | 图名 |
| `description` | string | 描述 |
| `nodes` | Consensus[] | 节点共识 |
| `edges` | ConsensusRelation[] | 关系边 |
| `node_positions` | map | 节点坐标，键为共识 ID，值为 `{ "x", "y" }` |
| `created_at` | timestamp | 创建时间 |
| `updated_at` | timestamp | 更新时间 |

### 备忘 Memo

备忘是一次沟通的收口记录。它把「哪些人、在什么时间、基于哪些消息、认了什么」冻结成一条有身份、可引用、可追溯的结论，供人确认后留存，也供下游当材料取用。

备忘没有验收判据，只有确认：它不追求「合格」，只追求「可追溯地记住认了什么」。

| 字段 | 类型 | 说明 |
|------|----------|------|
| `id` | string | 备忘 ID，可被引用 |
| `title` | string | 主题 |
| `body` | string | 结论正文，长邮件式陈述；`settled` 后冻结 |
| `status` | string | `open` / `settled` / `archived` |
| `consensus_id` | string\|null | 认下的那条结论，指向 Consensus；`settled` 时必填 |
| `participants` | string[] | 参与人；`settled` 时冻结 |
| `source_message_ids` | string[] | 来源消息，构成血缘；只追加 |
| `settled_at` | timestamp\|null | 冻结时刻，系统注入，不可改 |
| `settled_by` | string\|null | 拍板人 |
| `created_at` | timestamp | 创建时间 |
| `updated_at` | timestamp | 更新时间 |

状态机：

```
open ──settle──> settled ──archive──> archived
```

| 状态 | 含义 | 可做 |
|------|------|------|
| `open` | 沟通进行中，结论未冻结 | 追加来源消息、改 `title` / `body` |
| `settled` | 已标记共识，结论冻结 | 只可归档 |
| `archived` | 已归档，只读 | 无 |

不变量：

- **一次沟通一条**：一条备忘对应一个参与者集合加一个时间窗，跨沟通不合并。
- **来源只追加**：`source_message_ids` 不可删除、不可改写。
- **结论人工绑定**：`settle` 只能由人触发，AI 不得自动 settle。
- **消息不重复归属**：同一条消息不得同时属于多条备忘。
- **冻结不可改**：`settled` 后 `body`、`consensus_id`、`participants`、`settled_at`、`settled_by` 不可修改。
- **归档只读**：`archived` 后全部字段只读，血缘链锁定。
- **可追溯**：任意备忘可逆向查到来源消息与共识。

## 消息 API

消息读写都要登录，且只能看到自己参与的消息。没有 `sender` / `recipients` 的历史消息视为公共消息，对所有登录用户可见。

### 发送消息

```http
POST /messages
Authorization: Bearer <qtcloud-auth 用户凭据>
Content-Type: application/json

{
  "content": "支付失败的时候，用户应该能一键重试。",
  "recipients": ["alice", "bob"]
}
```

发送人由身份云 `/userinfo` 派生（`username`，缺失时用 `sub`），客户端不能指定。`recipients` 按不区分大小写去重，必须至少一个。成功返回 `201 Created` 与完整 Message。

### 列出消息

```http
GET /messages
Authorization: Bearer <qtcloud-auth 用户凭据>
```

返回当前用户发送或接收的消息数组（按创建时间升序），同时带上无收发人的历史消息。未登录返回 `401`。

### 获取消息详情

```http
GET /messages/{id}
Authorization: Bearer <qtcloud-auth 用户凭据>
```

只允许发送人与收件人读取；不属于当前用户时返回 `404`，不暴露消息是否存在。消息正文不可修改。

## 共识 API

### 创建共识

```http
POST /consensuses
Content-Type: application/json
```

```json
{
  "title": "Studio 优先上线共识页面",
  "description": "v0.1 先打通 CLI 写入、Provider 持久化、Studio 展示。"
}
```

响应状态码：`201 Created`。

```json
{
  "id": "7d7a20cfd7d3446eaf4b9c531f9e3c18",
  "title": "Studio 优先上线共识页面",
  "description": "v0.1 先打通 CLI 写入、Provider 持久化、Studio 展示。",
  "status": "proposed",
  "created_at": "2026-08-29T04:00:00Z",
  "updated_at": "2026-08-29T04:00:00Z"
}
```

### 列出共识

```http
GET /consensuses?page=1&page_size=20
```

`page_size` 默认值为 20，最大值为 100；超过最大值时按 100 处理。

```json
{
  "items": [],
  "total": 0,
  "page": 1,
  "page_size": 20
}
```

### 获取共识详情

```http
GET /consensuses/{id}
```

找不到记录时返回 `404` 和 `{ "error": "not found" }`。

### 更新共识

```http
PUT /consensuses/{id}
Content-Type: application/json
```

```json
{
  "title": "更新后的标题",
  "description": "更新后的描述"
}
```

已确认或已废弃的共识不能再编辑标题和描述，更新时返回 `409 Conflict`。

### 确认共识

```http
POST /consensuses/confirm
Content-Type: application/json
```

```json
{ "consensus_id": "7d7a20cfd7d3446eaf4b9c531f9e3c18" }
```

### 废弃共识

```http
POST /consensuses/deprecate
Content-Type: application/json
```

```json
{ "consensus_id": "7d7a20cfd7d3446eaf4b9c531f9e3c18" }
```

## 共识图 API

共识图是 DAG，用来保存共识之间的可扩展链路。

```http
POST   /consensus-graphs
GET    /consensus-graphs
GET    /consensus-graphs/{id}
PUT    /consensus-graphs/{id}
POST   /consensus-graphs/{id}/nodes
DELETE /consensus-graphs/{id}/nodes/{consensus_id}
PUT    /consensus-graphs/{id}/nodes/{consensus_id}/position
POST   /consensus-graphs/{id}/relations
POST   /consensus-graphs/{id}/edges
DELETE /consensus-graphs/{id}/edges/{relation_id}
```

`POST /consensus-graphs/{id}/relations` 会原子创建关系并加入图；如果会形成环，返回 `409 Conflict` 且不会写入孤立关系。

### 更新共识图节点位置

节点位置属于具体共识图的展示布局数据，不会修改共识本身。Studio 在节点拖动结束后调用此接口保存位置。

```http
PUT /consensus-graphs/{id}/nodes/{consensus_id}/position
Content-Type: application/json
```

请求体：

```json
{
  "x": 420,
  "y": 430
}
```

响应为更新后的完整共识图：

```json
{
  "id": "graph-id",
  "name": "共识追溯图",
  "description": "团队共识的可编辑决策网络。",
  "nodes": [],
  "edges": [],
  "node_positions": {
    "consensus-id": {
      "x": 420,
      "y": 430
    }
  },
  "created_at": "2026-08-29T10:00:00Z",
  "updated_at": "2026-08-29T10:05:00Z"
}
```

约束：

- `x` 和 `y` 必须同时提供，并且必须是有限数字。
- 坐标绝对值不能超过 `100000`。
- 单次请求体最大为 `1024` 字节。
- 位置按 `graph_id + consensus_id` 独立保存；切换图谱不会复用其他图的位置。
- 更新位置会更新共识图的 `updated_at`，不会更新共识节点的 `updated_at`。

错误响应：

| 状态码 | 场景 |
|--------|------|
| `400 Bad Request` | 请求体格式错误、缺少坐标、坐标非法或请求体超限 |
| `404 Not Found` | 共识图或指定节点不存在 |

## 共识关系 API

全局关系接口可用于复用或管理关系：

```http
POST   /consensus-relations
GET    /consensus-relations/{id}
DELETE /consensus-relations/{id}
GET    /consensuses/{id}/relations?direction=incoming|outgoing|all
```

## 备忘 API

备忘覆盖一次沟通从进行到收口的完整过程：创建、追加来源、标记共识、归档、追溯。

```http
POST   /memos
GET    /memos?page=1&page_size=20&status=open
GET    /memos/{id}
PUT    /memos/{id}
POST   /memos/{id}/messages
POST   /memos/{id}/settle
POST   /memos/{id}/archive
GET    /memos/{id}/lineage
```

### 创建备忘

```http
POST /memos
Content-Type: application/json
```

```json
{
  "title": "支付超时处理方案",
  "body": "",
  "participants": ["user-laozhang", "user-xiaolin", "user-amei"],
  "source_message_ids": ["msg-20260824091701"]
}
```

`title` 必填；其余字段可省略。新建的备忘状态为 `open`。

响应状态码：`201 Created`。

```json
{
  "id": "memo-001",
  "title": "支付超时处理方案",
  "body": "",
  "status": "open",
  "consensus_id": null,
  "participants": ["user-laozhang", "user-xiaolin", "user-amei"],
  "source_message_ids": ["msg-20260824091701"],
  "settled_at": null,
  "settled_by": null,
  "created_at": "2026-08-24T02:03:00Z",
  "updated_at": "2026-08-24T02:03:00Z"
}
```

### 列出备忘

```http
GET /memos?page=1&page_size=20&status=open
```

`status` 可选，取 `open` / `settled` / `archived`；不传则列全部。`page_size` 默认 20，最大 100。

```json
{
  "items": [],
  "total": 0,
  "page": 1,
  "page_size": 20
}
```

### 获取备忘详情

```http
GET /memos/{id}
```

响应完整的备忘对象，找不到时返回 `404`。

### 更新备忘

```http
PUT /memos/{id}
Content-Type: application/json
```

```json
{
  "title": "支付超时处理方案（修订）",
  "body": "现行超时处理以方案一为准。"
}
```

只允许在 `open` 状态下修改 `title` 与 `body`；`settled` 或 `archived` 时返回 `409 Conflict`。

### 追加来源消息

```http
POST /memos/{id}/messages
Content-Type: application/json
```

```json
{ "message_ids": ["msg-20260828142100"] }
```

来源消息只追加、不可删改。消息不存在返回 `404`；已被其他备忘占用返回 `409 Conflict`；`archived` 后返回 `409 Conflict`。响应为更新后的完整备忘。

### 标记共识

把一次沟通收口：人工选定结论，原子创建一条已确认共识并绑定到备忘，同时冻结时间戳与参与人。

```http
POST /memos/{id}/settle
Content-Type: application/json
```

```json
{
  "conclusion": {
    "title": "支付超时处理采用方案一",
    "description": "方案一改动小、风险可控，团队一致同意采用。"
  },
  "participants": ["user-laozhang", "user-xiaolin", "user-amei"],
  "settled_by": "user-xiaolin",
  "body": "根据团队讨论共识，支付超时处理采用方案一：改动小、风险可控。"
}
```

- `settled_by` 必填，表示拍板人；`settle` 只能由人触发。
- `body` 可选，省略时由 `conclusion` 生成。
- 仅 `open` 状态可标记；否则返回 `409 Conflict`。
- 成功后备忘状态转为 `settled`，`consensus_id`、`body`、`participants`、`settled_at`、`settled_by` 冻结。

响应为更新后的完整备忘：

```json
{
  "id": "memo-001",
  "title": "支付超时处理方案",
  "body": "根据团队讨论共识，支付超时处理采用方案一：改动小、风险可控。",
  "status": "settled",
  "consensus_id": "7d7a20cfd7d3446eaf4b9c531f9e3c18",
  "participants": ["user-laozhang", "user-xiaolin", "user-amei"],
  "source_message_ids": ["msg-20260824091701"],
  "settled_at": "2026-08-28T14:23:00Z",
  "settled_by": "user-xiaolin",
  "created_at": "2026-08-24T02:03:00Z",
  "updated_at": "2026-08-28T14:23:00Z"
}
```

### 归档备忘

```http
POST /memos/{id}/archive
```

仅 `settled` 状态可归档；否则返回 `409 Conflict`。归档后全部字段只读，血缘链锁定。响应为更新后的完整备忘，`status` 为 `archived`。

### 追溯血缘

```http
GET /memos/{id}/lineage
```

响应从来源消息到共识的完整链路：

```json
{
  "memo_id": "memo-001",
  "source_messages": [
    {
      "id": "msg-20260824091701",
      "content": "支付失败的时候，用户应该能一键重试。",
      "type": "user",
      "created_at": "2026-08-24T01:17:00Z"
    }
  ],
  "consensus": {
    "id": "7d7a20cfd7d3446eaf4b9c531f9e3c18",
    "title": "支付超时处理采用方案一",
    "description": "方案一改动小、风险可控，团队一致同意采用。",
    "status": "confirmed",
    "created_at": "2026-08-28T14:23:00Z",
    "updated_at": "2026-08-28T14:23:00Z"
  },
  "settled_at": "2026-08-28T14:23:00Z",
  "settled_by": "user-xiaolin"
}
```

未收口的备忘 `consensus` 为 `null`。

## 规划接口

以下接口属于消息摄取（v0.2）与溯源补齐，尚未实现，此处只固定口径：

```http
POST /messages        # 幂等写入消息，按 (source, source_id) 去重
POST /relations       # 写入消息与共识的溯源关系
GET  /consensuses/{id}/messages
```

## 健康检查

```http
GET /healthz
```

响应：

```json
{ "status": "ok", "version": "0.1.0-alpha.6", "driver": "oss" }
```

## 浏览器访问

默认 CORS 白名单：

- `https://studio.connect.cloud.quanttide.com`
- `http://localhost:*`
- `http://127.0.0.1:*`

生产部署如果改用其他 Studio 域名，需要设置 `CONNECT_ALLOWED_ORIGINS`，例如：

```bash
CONNECT_ALLOWED_ORIGINS=https://studio.connect.cloud.quanttide.com,https://preview.example.com
```

不在白名单中的带 `Origin` 预检请求返回 `403`。

## 鉴权

消息的发送与读取（含消息详情）都要登录，只返回当前用户参与的消息；其余 `GET` 接口公开。所有写入接口（`POST` / `PUT` / `DELETE`，含 `POST /messages`）一律要求
`Authorization: Bearer <qtcloud-auth 用户凭据>`，由身份云 `/userinfo` 校验（JWT 与 PAT 均覆盖）。
缺凭据或凭据无效回 `401` 并带 `WWW-Authenticate` 挑战头，身份云不可用回 `502`。

没有关闭开关。凭据由调用方自备：Studio 登录页用账号密码换令牌（`/oauth/token` password 模式）；
CLI 先跑 `qtcloud-auth login`，令牌从身份云共享凭据文件 `~/.config/quanttide/credentials.json` 按身份云地址取（`QTCLOUD_CREDENTIALS` 可改路径；`--auth` / `QTCLOUD_CONNECT_AUTH_URL` 改身份云地址，默认 `https://api.quanttide.com/qtcloud-auth`），CLI 的共识读操作（`list` / `show`）不带令牌，取不到直接报错不静默降级。公网部署仍必须放在 HTTPS 与限流网关之后。

## 错误响应

除健康检查外，错误统一返回 JSON：

```json
{ "error": "not found" }
```

| 状态码 | 场景 |
|--------|------|
| `400 Bad Request` | 请求体格式错误、必填字段缺失或超长 |
| `404 Not Found` | 目标资源不存在 |
| `409 Conflict` | 状态冲突：已确认共识不可改、形成环、备忘状态不允许当前操作 |
| `500 Internal Server Error` | 存储或其他内部错误 |
