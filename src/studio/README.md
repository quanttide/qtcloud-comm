# qtcloud-connect Studio

Flutter 工作台：地址齐了先登录（身份云账号密码换令牌），登录后导航栏有消息、备忘与共识三个入口，进入消息页面。三个页面各自的结构与数据来源见 [Studio 页面参考](../../docs/api-references/studio.md)。

消息页面从 Provider 加载自己发送或接收的消息列表与详情，左侧列表、右侧正文；右上角“发消息”填收件人与正文，发送人由登录凭据派生。

备忘页面从 Provider 加载备忘列表与血缘，左侧列表、右侧收口详情，可按状态筛选与刷新；列表与详情之上可新建备忘、编辑、追加来源、标记共识与归档，写请求直接打到 Provider 接口。

共识追溯页面不是固定示例图，而是从 Provider 加载 `ConsensusGraph`。顶部图谱切换按钮可在多张任务图之间切换，新建图谱会独立保存；工具栏可添加和编辑共识、纳入已有共识、建立自定义类型关联。画布支持缩放、平移和节点拖动，右侧面板展示节点详情以及入边/出边。

## 本地开发

```bash
flutter pub get
flutter run -d chrome \
  --dart-define=QTCLOUD_CONNECT_PROVIDER_URL=http://localhost:8000 \
  --dart-define=QTCLOUD_AUTH_BASE_URL=https://api.quanttide.com/qtcloud-auth
```

两个参数都必给，缺一个就停在配置提示，不静默白屏。Provider 写接口一律要身份云凭据，所以本地也要能登身份云。部署到 `https://studio.connect.cloud.quanttide.com` 时，Provider 的 CORS 白名单要包含该来源（默认已放行）。

令牌只在内存里：刷新网页要重新登录；消息读写与写接口带 `Authorization: Bearer`，其余读接口公开。

## 验证

```bash
flutter analyze
flutter test
flutter build web --release --base-href /
```

## 发布

推 `studio/*` 标签即上线，门禁（analyze / test）过了才构建上传：

```bash
git tag studio/v0.1.0-alpha.5
git push origin studio/v0.1.0-alpha.5
```

流水线为 `.github/workflows/release-studio.yml`：`flutter build web --release --no-web-resources-cdn`（`QTCLOUD_CONNECT_PROVIDER_URL` 与 `QTCLOUD_AUTH_BASE_URL` 固定为生产网关地址，只依赖网关）→ `ossutil cp` 到 `qtcloud-connect-studio` → 刷新 CDN。桶、CDN 域名、HTTPS 强制与 DNS 记录由 `manifests/terraform/studio.tf` 声明。
