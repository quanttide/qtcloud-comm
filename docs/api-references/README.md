# API 参考文档

本目录记录 qtcloud-connect 当前可用的接口。v0.1 的重点是打通
`Provider -> CLI -> Studio` 的共识追溯闭环。

## 文档结构

| 文档 | 说明 |
|------|------|
| [Provider API](provider.md) | Go Provider 的接口清单、数据模型与错误响应 |
| [Studio 页面参考](studio.md) | Flutter 工作台的导航与三个页面 |

端点的唯一口径在 [Provider API](provider.md)，页面的唯一口径在 [Studio 页面参考](studio.md)，本页只列概览，不重复接口清单。

## Provider 概览

- **地址**：线上只走网关 `https://api.quanttide.com/qtcloud-connect`，本机开发 `http://localhost:8000`
- **实现**：Go（持久层与服务骨架来自 `quanttide-core`，`file` / `oss` 双驱动）
- **认证**：读取公开，写接口要身份云用户凭据；完整口径见 [Provider API](provider.md#鉴权)
- **CORS**：默认允许 `https://studio.connect.cloud.quanttide.com` 和本地开发端口

## 资源

- 消息：发送与读取（需登录，只返回自己参与的消息）
- 共识：增删改查与状态确认
- 共识关系与共识图：DAG 组织
- 备忘：创建、追加来源、收口、归档与血缘追溯（已实现），从消息自动草拟留到 v0.3

Studio 用三个页面读取这些资源：消息页面收发消息，备忘页面看收口记录，共识页面看共识图，见 [Studio 页面参考](studio.md)。

## CLI 示例

```bash
qtcloud-connect consensus create --title "共识标题" --description "共识描述"
qtcloud-connect consensus list
qtcloud-connect consensus show <consensus-id>
qtcloud-connect consensus update <consensus-id> --title "新标题" --description "新描述"
qtcloud-connect consensus confirm <consensus-id>
qtcloud-connect consensus deprecate <consensus-id>
```

默认数据面地址是生产网关 `https://api.quanttide.com/qtcloud-connect`，用 `--provider` 或 `QTCLOUD_CONNECT_PROVIDER_URL` 覆盖（本机联调指 `http://localhost:8000`）。

## 后续 API 路线

- v0.2：消息摄取与溯源接口，接适配层镜像。
- v0.3：Message -> Consensus -> Memo 共识加工管道。
- v0.4：把共识生产线接入 qtdata 等业务系统。
