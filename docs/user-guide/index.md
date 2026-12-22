# 用户指南详细内容

## 使用流程

### 1. 记录共识

团队形成阶段性结论后，用 CLI 写入 Provider：

```bash
qtcloud-connect consensus create \
  --title "Studio 优先上线共识页面" \
  --description "v0.1 先打通 CLI 写入、Provider 持久化、Studio 展示。"
```

命令会返回共识 ID、状态和时间戳。后续更新、确认、废弃都使用该 ID。

写接口一律要身份云凭据。先用身份云命令行登录（设备码，令牌落到共享凭据文件），之后 CLI 自动按身份云地址取令牌（完整口径见 [Provider API](../api-references/provider.md) 的鉴权一节）：

```bash
qtcloud-auth login
```

### 2. 收发消息、查看备忘与共识

命令行可以查共识列表与详情（读操作不需要登录）：

```bash
qtcloud-connect consensus list
qtcloud-connect consensus show <consensus-id>
```

Studio 打开先停在登录页，用身份云账号密码登录后，才出现左侧导航栏与消息、备忘、共识三个页面；启动时停在消息页面。消息页面列出自己发送或接收的消息，选中一条可以看正文、发送人、收件人、类型与时间；右上角“发消息”填收件人与正文即可发给其他成员。备忘页面列出收口记录，选中一条可以看结论正文、参与人、收口信息，以及它认下的共识和来源消息。

备忘页面也能写：右上角新建备忘，表格右侧切换状态，详情顶部按状态给出编辑、追加来源、标记共识与归档。标记共识只能用人工触发，在对话框里填结论标题、描述与拍板人。

切到共识页面会打开共识追溯图，显示 Provider 返回的共识图。顶部双向箭头可切换不同任务图，新建图谱不会覆盖已有内容。点击节点可以查看标题、描述、状态、创建时间和更新时间；也可以新增共识、纳入已有共识、编辑提议中的共识，或为两个节点建立自定义类型的关联。

### 3. 更新状态

```bash
qtcloud-connect consensus update <consensus-id> --title "新标题" --description "新描述"
qtcloud-connect consensus confirm <consensus-id>
qtcloud-connect consensus deprecate <consensus-id>
```

状态含义：

| 状态 | 含义 |
|------|------|
| `proposed` | 提议中，尚未确认 |
| `confirmed` | 已确认，可作为当前团队共识 |
| `deprecated` | 已废弃，不再作为当前共识 |

## 常见问题

### Provider 未连接

线上只依赖网关地址，本机联调才需要 Provider。确认 Provider 正在运行：

```bash
cd src/provider
go run cmd/server/main.go
```

CLI 用 `--provider http://localhost:8000` 指向本机（默认是生产网关）；Studio 本机构建传 `--dart-define=QTCLOUD_CONNECT_PROVIDER_URL=http://localhost:8000` 与 `--dart-define=QTCLOUD_AUTH_BASE_URL=https://api.quanttide.com/qtcloud-auth`。

### Studio 看不到新增记录

点击 Studio 右上角刷新按钮；如果仍不可见，先用 `qtcloud-connect consensus list` 确认 Provider 中是否存在记录。共识记录存在但不在图上时，使用“纳入已有共识”把它加入当前图。

### 公网部署是否可以直接开放 Provider

不可以。Provider 写接口一律要身份云凭据（`Authorization: Bearer`，凭据由身份云 `/userinfo` 校验）；线上客户端只依赖网关地址，公网环境仍必须放在 HTTPS、限流网关之后。

### Studio 一直停在登录页

先看报错文案：账号或密码错就直接提示登录失败；如果是「账号系统正在唤醒，请稍候…」，是身份云冷启动，等重试跑完即可；若停在「未配置地址」，是构建产物缺少 `QTCLOUD_CONNECT_PROVIDER_URL` / `QTCLOUD_AUTH_BASE_URL`（线上流水线已固定网关地址），要重新构建。

## 后续路线

- v0.2：飞书能力退出，消息从适配层镜像接入，共识可溯源到原始消息。
- v0.3：从消息草拟共识，生成 Memo。
- v0.4：接入 qtdata 等业务系统，扩展企业微信。
