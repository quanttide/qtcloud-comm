# 更新日志

本 scope 为 `studio`（量潮沟通云工作台），版本号与 tag 由用户定；发布走 `studio/*` tag，
推 tag 后由 `.github/workflows/release-studio.yml` 构建 Flutter Web 并发布到
`qtcloud-connect-studio` 桶与 CDN `studio.connect.cloud.quanttide.com`。

## [0.1.0-alpha.1] - 2026-12-21

### Added

- 导航栏上线备忘与共识两个入口，应用启动进入备忘页面。
- 备忘页面：从 Provider 加载备忘列表与血缘，按状态筛选与刷新；可新建备忘、编辑、追加来源、标记共识与归档，写请求直打 Provider 接口。
- 共识追溯页面：从 Provider 加载 `ConsensusGraph`，可在多张任务图之间切换与新建；工具栏可添加和编辑共识、纳入已有共识、建立自定义类型关联；画布支持缩放、平移与节点拖动，右栏展示节点详情及入边/出边。
- 部署：新增 `manifests/terraform/studio.tf`（桶 + CDN + HTTPS 强制 + DNS）与 `.github/workflows/release-studio.yml`（门禁 + tag 发布）；工作台构建时固定 `CONNECT_PROVIDER_ENDPOINT` 指向 Provider 的 FC 地址。
- 页面参考：`docs/api-references/studio.md` 用 ASCII 描述两个页面，并列出可写字段矩阵。
