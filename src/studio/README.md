# qtcloud-connect Studio

Flutter 工作台，导航栏有备忘与共识两个入口，应用启动进入备忘页面。两个页面各自的结构与数据来源见 [Studio 页面参考](../../docs/api-references/studio.md)。

备忘页面从 Provider 加载备忘列表与血缘，左侧列表、右侧收口详情，可按状态筛选与刷新；列表与详情之上可新建备忘、编辑、追加来源、标记共识与归档，写请求直接打到 Provider 接口。

共识追溯页面不是固定示例图，而是从 Provider 加载 `ConsensusGraph`。顶部图谱切换按钮可在多张任务图之间切换，新建图谱会独立保存；工具栏可添加和编辑共识、纳入已有共识、建立自定义类型关联。画布支持缩放、平移和节点拖动，右侧面板展示节点详情以及入边/出边。

## 本地开发

```bash
flutter pub get
flutter run -d chrome --dart-define=CONNECT_PROVIDER_ENDPOINT=http://localhost:8000
```

`CONNECT_PROVIDER_ENDPOINT` 默认值为 `http://localhost:8000`。生产环境部署到
`https://studio.connect.cloud.quanttide.com` 时，需要确保 Provider 的 CORS 白名单包含该来源。Studio 是静态 Web 产物，不携带任何令牌；Provider 打开写入鉴权（`QTCLOUD_CONNECT_AUTH=on`）后，写入需由网关或反向代理带用户凭据。

## 验证

```bash
flutter analyze
flutter test
flutter build web --release --base-href /
```

## 发布

推 `studio/*` 标签即上线，门禁（analyze / test）过了才构建上传：

```bash
git tag studio/v0.1.0-alpha.1
git push origin studio/v0.1.0-alpha.1
```

流水线为 `.github/workflows/release-studio.yml`：`flutter build web --release --no-web-resources-cdn`（`--dart-define=CONNECT_PROVIDER_ENDPOINT` 指向 Provider 的 FC 地址）→ `ossutil cp` 到 `qtcloud-connect-studio` → 刷新 CDN。桶、CDN 域名、HTTPS 强制与 DNS 记录由 `manifests/terraform/studio.tf` 声明。
