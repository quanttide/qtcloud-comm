# qtcloud-connect Studio

Flutter 工作台，当前默认入口是共识追溯页面。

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
