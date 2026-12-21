# 用户指南

v0.1 的用户目标是把团队共识记录下来，并在 Studio 里查看收口记录与共识追溯图。

## 当前可用能力

- 使用 CLI 创建、查看、更新、确认和废弃共识。
- 使用 Studio 在备忘页面查看收口记录、参与人、来源消息与血缘，并新建备忘、追加来源、标记共识与归档。
- 使用 Studio 在共识页面查看共识列表和详情。
- 通过 Provider 持久化共识与备忘的标题、描述、状态和时间戳。

## 快速开始

1. 启动 Provider：`cd src/provider && go run cmd/server/main.go`
2. 创建共识：`qtcloud-connect consensus create --title "共识标题" --description "共识描述"`
3. 打开 Studio：`cd src/studio && flutter run -d chrome`
4. 在备忘页面查看收口记录，切到共识页面点击共识节点查看详情。

## 常用命令

```bash
qtcloud-connect consensus list
qtcloud-connect consensus show <consensus-id>
qtcloud-connect consensus update <consensus-id> --title "新标题" --description "新描述"
qtcloud-connect consensus confirm <consensus-id>
qtcloud-connect consensus deprecate <consensus-id>
```

## 注意事项

- 默认 Provider 地址是 `http://localhost:8000`，可通过 `--endpoint` 覆盖。
- Studio 默认读取同一个 Provider 地址，可通过 `--dart-define=CONNECT_PROVIDER_ENDPOINT=...` 覆盖。
- 公网环境的认证、HTTPS 和限流由部署网关提供；v0.1 Provider 不内置登录。

## 后续路线

- v0.2：飞书能力退出，消息从适配层镜像接入，共识可溯源到原始消息。
- v0.3：从消息草拟共识，生成 Memo。
- v0.4：接入 qtdata 等业务系统，扩展企业微信。
