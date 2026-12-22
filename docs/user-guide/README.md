# 用户指南

v0.1 的用户目标是把团队共识记录下来，并在 Studio 里查看原始消息、收口记录与共识追溯图。

## 当前可用能力

- 使用 CLI 创建、查看、更新、确认和废弃共识。
- 使用 Studio 在消息页面给其他成员发消息，并查看自己发送或接收的消息。
- 使用 Studio 在备忘页面查看收口记录、参与人、来源消息与血缘，并新建备忘、追加来源、标记共识与归档。
- 使用 Studio 在共识页面查看共识列表和详情。
- 通过 Provider 持久化共识与备忘的标题、描述、状态和时间戳。

## 快速开始

1. 登录身份云（写操作要令牌，读操作不用）：`qtcloud-auth login`
2. 创建共识：`qtcloud-connect consensus create --title "共识标题" --description "共识描述"`
3. 打开 Studio：线上 <https://studio.connect.cloud.quanttide.com>；本机先启动 Provider 再 `flutter run -d chrome`，构建参数见[注意事项](#注意事项)。
4. 在消息页面发消息给其他成员并查看自己参与的消息，切到备忘页面查看收口记录，切到共识页面点击共识节点查看详情。

## 常用命令

```bash
qtcloud-connect consensus list
qtcloud-connect consensus show <consensus-id>
qtcloud-connect consensus update <consensus-id> --title "新标题" --description "新描述"
qtcloud-connect consensus confirm <consensus-id>
qtcloud-connect consensus deprecate <consensus-id>
```

## 注意事项

- 线上只依赖网关地址：数据面 `https://api.quanttide.com/qtcloud-connect`，身份云 `https://api.quanttide.com/qtcloud-auth`。
- CLI 默认连生产网关，用 `--provider` 或 `QTCLOUD_CONNECT_PROVIDER_URL` 覆盖（本机联调指 `http://localhost:8000`）。
- CLI 写操作先 `qtcloud-auth login`，令牌从共享凭据文件按身份云地址取（`--auth` 或 `QTCLOUD_CONNECT_AUTH_URL`）。
- Studio 构建必给 `QTCLOUD_CONNECT_PROVIDER_URL` 与 `QTCLOUD_AUTH_BASE_URL`，缺一个停在配置提示。
- 公网环境仍需 HTTPS 与限流网关；Provider 写接口一律要身份云凭据，没有关闭开关。

## 后续路线

- v0.2：飞书能力退出，消息从适配层镜像接入，共识可溯源到原始消息。
- v0.3：从消息草拟共识，生成 Memo。
- v0.4：接入 qtdata 等业务系统，扩展企业微信。
