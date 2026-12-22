# 更新日志

本项目的所有重要变更都将记录在此文件中。

格式基于 [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)，
项目遵循 [语义化版本](https://semver.org/spec/v2.0.0.html) 规范。

> CLI scope 变更见 `src/cli/CHANGELOG.md`（对应 `cli/*` 版本线）。

## [未发布]

### Added

- Studio: 新增消息页面，可给其他成员发消息，并读取自己发送或接收的消息，展示正文、发送人、收件人、生产者类型与时间。
- Provider: 新增 `POST /messages`，发送人由身份云凭据派生；消息读取只返回当前用户参与的消息；版本收口到 `0.1.0-alpha.6`。
- Studio: 版本收口到 `0.1.0-alpha.5`。
- 文档: Provider 消息 API 补发送与参与者可见性，Studio 页面参考补发消息表单与可写字段。
- 文档: Studio 页面参考补消息页面 ASCII，用户指南、开发指南与 README 同步三页导航。
- Studio: 新增备忘页面，读取备忘列表与血缘，支持状态筛选与刷新，并可新建备忘、编辑、追加来源、标记共识与归档。
- 文档: 新增 [Studio 页面参考](docs/api-references/studio.md)，用 ASCII 描述配套页面，并列出可写字段矩阵。
- 部署: Studio 上线，新增 `manifests/terraform/studio.tf`（桶、CDN、HTTPS 强制与 DNS）与 `.github/workflows/release-studio.yml`（`studio/*` 标签触发，门禁后构建并发布），产物落在 `qtcloud-connect-studio` 桶与 `studio.connect.cloud.quanttide.com`。
- 鉴权: 对齐 qtcloud-consult 的惯例：Provider 写接口一律要身份云凭据（移除 `QTCLOUD_CONNECT_AUTH` 开关）；Studio 加登录页与外壳门控（`QTCLOUD_CONNECT_PROVIDER_URL` + `QTCLOUD_AUTH_BASE_URL`）；CLI 改从 `qtcloud-auth login` 写下的共享凭据文件按身份云地址取令牌（写操作要令牌、读操作不要，移除 `CONNECT_AUTH_TOKEN`）。
- 网关: `qtcloud-connect` 的 31 条业务路由与健康检查登记进 `quanttide-platform/scripts/api-gateway/deploy.sh` 并发布到 RELEASE：去掉旧 `/api` 前缀、补齐备忘路由与消息发送 `POST /messages`，透传 `Authorization` 与列表/筛选查询参数。
- 线上地址: 只依赖网关地址——Studio 构建参数固定为 `https://api.quanttide.com/qtcloud-connect` 与 `https://api.quanttide.com/qtcloud-auth`（不再引用 FC 直连）；CLI 默认数据面改为生产网关，`--provider` / `QTCLOUD_CONNECT_PROVIDER_URL` 覆盖。

### Changed

- Studio: 共识追溯页面不再自带导航栏，导航由外壳统一承载。
- 发布: `release-cli` 工作流修正版本号输出与 crates.io 查询（去掉 `v` 前缀、带 User-Agent），`publish-crate` 不再因 403 失败。

## [0.1.0] - 2026-08-31

### Added

- 增加 v0.1 跨组件验收脚本，验证 Provider、CLI 和共识图 API 的最小闭环。
- 增加 v0.1 验收记录，明确当前交付范围和 v0.2 的功能边界。

### Changed

- CLI 发布工作流现在会将三平台二进制上传到 GitHub Release，并自动标记预发布版本。

### Added

- Provider: 新增共识创建、列表、详情、更新、确认和废弃接口，并补充 SQLite 存储测试。
- Studio: 默认入口切换为共识追溯页面，支持从 Provider 读取共识列表。

### Changed

- 文档更新为当前 Go Provider、Rust CLI、Flutter Studio 的真实运行方式。

### Fixed

- Provider 首次启动时自动创建默认 SQLite 数据目录。
- Provider 共识列表分页参数过大时不再触发切片越界 panic。
- CLI 发布工作流在重试同一版本时会跳过 crates.io 重复发布。

## [0.0.3] - 2026-08-28

### Changed

- 重构文档目录结构：将 docs/ 目录从按文档类型分类改为按用户角色分类
  - 新增 user-guide/：用户指南，包含操作手册、功能说明、常见问题
  - 新增 dev-guide/：开发者指南，包含架构设计、开发环境、编码规范
  - 新增 api-references/：API 参考文档，包含接口文档、CLI 命令、数据模型
  - 移除旧目录：brd/、mrd/、prd/、ixd/、qa/、adr/、dev/、user/
- 更新文档导航和索引，提供按角色和按功能的快速导航
- 完善 API 参考文档，包含详细的接口说明和示例
- 更新 README.md 中的仓库目录结构说明

## [0.0.2] - 2026-05-17

### Added

- Provider: FastAPI provider with storage, agents, API routes (38 单元测试)
- CLI: Typer CLI client 调用 Provider API（含集成测试）
- CLI: Provider API 子进程集成测试
- 聊天与会话生命周期集成测试
- PRD、IXD、用户指南等产品文档

### Changed

- CLI: 迁移至 Typer，API 路由从 /api/v1 改为 /api
- Provider: SQLite 数据库移至 data/ 目录，修复 SQLite 线程安全问题

### Fixed

- CLI: httpx 超时配置适配 LLM 请求

### Removed

- 废弃 docs/qa 文档

## [0.0.1] - 2026-01-04

### 前端

增加白板页面

### 产品需求文档

- 增加用户故事地图

### 交互设计文档

- 增加对话、白板、画布三个交互模式
- 增加白板页面组件设计
