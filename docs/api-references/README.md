# API 参考文档

本目录记录 qtcloud-connect 当前可用的接口。v0.1 的重点是打通
`Provider -> CLI -> Studio` 的共识追溯闭环。

## 文档结构

| 文档 | 说明 |
|------|------|
| [Provider API](provider.md) | Go Provider 的接口清单、数据模型与错误响应 |
| [Studio 页面参考](studio.md) | Flutter 工作台的导航与两个页面 |

端点的唯一口径在 [Provider API](provider.md)，页面的唯一口径在 [Studio 页面参考](studio.md)，本页只列概览，不重复接口清单。

## Provider 概览

- **基础 URL**：`http://localhost:8000`（接口直挂根路径，不带 `/api` 前缀）
- **实现**：Go（持久层与服务骨架来自 `quanttide-core`，`file` / `oss` 双驱动）
- **认证**：读取公开；写入面鉴权由 `quanttide-auth` 提供（`QTCLOUD_CONNECT_AUTH=on` 时需身份云用户凭据，默认 `off` 仅限本地联调）；共享令牌 `CONNECT_AUTH_TOKEN` 已移除，公网部署仍必须放在认证、HTTPS、限流网关之后
- **CORS**：默认允许 `https://studio.connect.cloud.quanttide.com` 和本地开发端口

## 资源

- 消息：读取
- 共识：增删改查与状态确认
- 共识关系与共识图：DAG 组织
- 备忘：创建、追加来源、收口、归档与血缘追溯（已实现），从消息自动草拟留到 v0.3

Studio 用两个页面读取这些资源：备忘页面看收口记录，共识页面看共识图，见 [Studio 页面参考](studio.md)。

## CLI 示例

```bash
qtcloud-connect consensus create --title "共识标题" --description "共识描述"
qtcloud-connect consensus list
qtcloud-connect consensus show <consensus-id>
qtcloud-connect consensus update <consensus-id> --title "新标题" --description "新描述"
qtcloud-connect consensus confirm <consensus-id>
qtcloud-connect consensus deprecate <consensus-id>
```

`--endpoint` 可覆盖默认 Provider 地址 `http://localhost:8000`。

## 后续 API 路线

- v0.2：消息摄取与溯源接口，接适配层镜像。
- v0.3：Message -> Consensus -> Memo 共识加工管道。
- v0.4：把共识生产线接入 qtdata 等业务系统。
