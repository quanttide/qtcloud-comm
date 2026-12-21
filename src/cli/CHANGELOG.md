# CHANGELOG

## [0.1.0-rc.2] - 2026-12-21

### Changed

- 数据面默认地址改为生产网关 `https://api.quanttide.com/qtcloud-connect`；用全局 `--provider` 或 `QTCLOUD_CONNECT_PROVIDER_URL` 覆盖，移除子命令级 `--endpoint`。
- 写操作令牌改从身份云共享凭据文件按身份云地址取（`~/.config/quanttide/credentials.json`，`QTCLOUD_CREDENTIALS` 可改；`--auth` 或 `QTCLOUD_CONNECT_AUTH_URL` 指定地址，默认 `https://api.quanttide.com/qtcloud-auth`），先跑 `qtcloud-auth login` 登录；移除 `CONNECT_AUTH_TOKEN` 环境变量。
- 读操作（`list` / `show`）不带令牌；写操作取不到令牌直接报错，不静默降级成匿名写入。

## [0.1.0-rc.1] - 2026-08-29

### Added

- 共识 CLI：创建、列表、详情、更新、确认和废弃共识记录。
- Provider HTTP 客户端联调，支持通过 `--endpoint` 指定服务地址。

### Changed

- 发布前增加 `cargo fmt`、`cargo test`、`cargo clippy` 和 `cargo publish --dry-run` 门禁。

## [Unreleased]

### Added

- `consensus` 子命令：支持创建、列表、详情、更新、确认和废弃共识记录。

### Changed

- CLI 可直接调用 Go Provider 的 `/api/consensuses`，用于手动记录团队真实共识进展。

## [0.1.0-alpha.2] - 2026-08-24

### Added

- CI: `release-cli` 工作流照抄 qtcloud-devops 结构（check → 三平台构建 → `cargo publish` crates.io），tag `cli/*` 触发

### Changed

- CHANGELOG 归位至 `src/cli/`（CLI scope 版本线，对齐 qtcloud-devops/qtrecurit 约定）
- CI 版本/CHANGELOG 校验脚本落地（`scripts/validate-version.sh` / `validate-changelog.sh`）

### Removed

- 无

## [0.1.0-alpha.1] - 2026-08-24

### Added

- `mail` 招聘邮件封装（P1-P4）——模板化发送（草稿→确认→发送→日志）、模板查看、发送日志查询
- 模板机制（`MailTemplate` / `render_template` / `parse_vars`），机制保留、不写具体模板内容

### Changed

- 发送通道能力（LarkMailer / 模板机制 / 发送日志）保留在 CLI 内（曾抽独立 crate 后又撤销，通道能力回归 CLI）
- 包元数据补齐（description / license / repository），对齐 qtcloud-devops-cli 惯例

### Removed

- `referral` 子命令迁至招聘域 qtrecurit（凭证化人才推荐业务，issue #1）
- 招聘话术模板（referral/training/exam）随业务迁至 qtrecurit，`mail` 仅保留 raw 发送通道
