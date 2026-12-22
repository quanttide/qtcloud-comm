# 开发者指南

本目录记录 qtcloud-connect 的开发方式。v0.2 起的目标形态是沟通域的共识层：Provider 持久化消息、共识与关系，CLI 操作共识，Studio 收发消息并展示共识图；飞书适配在 qtcloud-feishu，本仓最终不直接调用平台。

## 文档结构

- [详细内容](index.md)：平台方向、边界、架构、当前目标与路线。
- [飞书功能废弃与移除](feishu-removal.md)：替代映射、冻结、分批删除与验收。

## 技术栈

- Provider：Go、标准库 `net/http`；持久层与服务骨架用 `quanttide-core`，写入面鉴权用 `quanttide-auth`
- CLI：Rust、clap、ureq
- Studio：Flutter、Dart、package:http

## 快速开始

```bash
# Provider
cd src/provider
go test ./...
go run cmd/server/main.go

# CLI
cd ../cli
cargo test --locked
cargo run -- --provider http://localhost:8000 consensus list

# Studio
cd ../studio
flutter analyze
flutter test
flutter run -d chrome \
  --dart-define=QTCLOUD_CONNECT_PROVIDER_URL=http://localhost:8000 \
  --dart-define=QTCLOUD_AUTH_BASE_URL=https://api.quanttide.com/qtcloud-auth
```

## 发布前检查

```bash
cd src/provider && go test ./... && go vet ./... && go build ./cmd/server
cd ../cli && cargo fmt --check && cargo test --locked && cargo clippy --locked -- -A warnings
cd ../studio && flutter analyze && flutter test && flutter build web --release --base-href /
```

v0.1 的跨组件验收可以直接运行：

```powershell
pwsh -NoProfile -File tests/verify-v0.1.ps1
```

公网部署只依赖网关地址（`https://api.quanttide.com/qtcloud-connect`，不暴露 FC 直连地址），且位于 HTTPS 与限流网关之后；消息读写与写入接口要身份云凭据（`Authorization: Bearer`），其余读接口公开，没有关闭开关。
