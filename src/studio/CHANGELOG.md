# 更新日志

本 scope 为 `studio`（量潮沟通云工作台），版本号与 tag 由用户定；发布走 `studio/*` tag，
推 tag 后由 `.github/workflows/release-studio.yml` 构建 Flutter Web 并发布到
`qtcloud-connect-studio` 桶与 CDN `studio.connect.cloud.quanttide.com`。

## [0.1.0-alpha.5] - 2026-12-22

### Added

- 消息页面支持发消息：右上角“发消息”打开表单，填收件人与正文，调用 `POST /messages`；发送人由登录令牌派生。
- 消息列表显示发送人 → 收件人，详情显示发送人、收件人与正文；只展示自己发送或接收的消息。
- `ConsensusApiClient` 新增 `createMessage()`；消息模型增加 `sender` 与 `recipients`。

### Changed

- 消息页从只读改为可发消息；空状态改为提示发一条消息或等其他成员发来消息。
- 文档：Provider 消息 API 补发送、登录读取与参与者可见性；Studio 页面参考补发消息表单与可写字段。

## [0.1.0-alpha.4] - 2026-12-22

### Added

- 消息页面：从 Provider 加载 `GET /messages` 列表与 `GET /messages/{id}` 详情，左列表右正文，支持刷新、加载与错误提示；消息正文不可修改，页面只读。
- `lib/models/message.dart`：消息模型独立成文件，`lib/models/memo.dart` 继续导出，血缘与消息页共用。
- `ConsensusApiClient` 新增 `listMessages()` 与 `getMessage(id)`；补裸数组响应的请求辅助方法。

### Changed

- 导航栏三个入口按消息、备忘、共识排列，登录后默认进入消息页面。
- 登录页文案改为“登录后查看消息、备忘与共识”。
- 文档：Studio 页面参考补消息页面 ASCII，用户指南、开发指南、README 同步三页导航与只读口径。

## [0.1.0-alpha.3] - 2026-12-21

### Changed

- 线上构建参数固定为 API 网关地址：`QTCLOUD_CONNECT_PROVIDER_URL=https://api.quanttide.com/qtcloud-connect`、`QTCLOUD_AUTH_BASE_URL=https://api.quanttide.com/qtcloud-auth`，不再引用 Provider 的 FC 直连地址，也不再从仓库变量覆盖。
- 数据面客户端默认地址与未配置提示同步为网关地址；配置提示直接给出网关构建参数示例。

## [0.1.0-alpha.2] - 2026-12-21

### Added

- 登录页与外壳门控：`QTCLOUD_CONNECT_PROVIDER_URL` 与 `QTCLOUD_AUTH_BASE_URL` 缺一个停在配置提示；地址齐了未登录停在登录页，登录后进导航外壳。对齐 qtcloud-consult 的鉴权惯例。
- `lib/auth/session.dart`：身份云客户端（`/healthz` 预热、`POST /oauth/token` password 模式换令牌，临时失败重试）。
- `lib/state/session_controller.dart`：登录态；令牌只存内存。
- `lib/app.dart`：外壳（配置提示 → 登录页 → 备忘与共识），数据面客户端按登录令牌只建一次。

### Changed

- `ConsensusApiClient` 支持 `token`，所有请求带 `Authorization: Bearer`（读公开但带上无妨）；401 统一提示「未登录或登录已过期」。
- 构建参数改名为 `QTCLOUD_CONNECT_PROVIDER_URL` / `QTCLOUD_AUTH_BASE_URL`（旧 `CONNECT_PROVIDER_ENDPOINT` 不再使用）。
- 文档：Studio 页面参考新增登录页 ASCII，开发指南与用户指南同步登录口径。

## [0.1.0-alpha.1] - 2026-12-21

### Added

- 导航栏上线备忘与共识两个入口，应用启动进入备忘页面。
- 备忘页面：从 Provider 加载备忘列表与血缘，按状态筛选与刷新；可新建备忘、编辑、追加来源、标记共识与归档，写请求直打 Provider 接口。
- 共识追溯页面：从 Provider 加载 `ConsensusGraph`，可在多张任务图之间切换与新建；工具栏可添加和编辑共识、纳入已有共识、建立自定义类型关联；画布支持缩放、平移与节点拖动，右栏展示节点详情及入边/出边。
- 部署：新增 `manifests/terraform/studio.tf`（桶 + CDN + HTTPS 强制 + DNS）与 `.github/workflows/release-studio.yml`（门禁 + tag 发布）；工作台构建时固定 `CONNECT_PROVIDER_ENDPOINT` 指向 Provider 的 FC 地址。
- 页面参考：`docs/api-references/studio.md` 用 ASCII 描述两个页面，并列出可写字段矩阵。
