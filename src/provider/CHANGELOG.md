# CHANGELOG

## [0.1.0-alpha.1] - 2026-12-14

### 变更

- 存储层按案例集口径重写：去掉 SQLite（`mattn/go-sqlite3`、cgo），改为 `Store` 接口 + `Config{Driver,Path,Key}` + 按驱动分发，`file` 给本地与 CI、`oss` 给生产；一个集合一个对象，整集合读出、整对象覆盖写，读失败一律报错不降级。
- 健康检查路径统一为 `GET /healthz`。
- 新增 `Dockerfile`（`CGO_ENABLED=0` 静态构建、非 root、`EXPOSE 8000`）、`manifests/terraform`（FC 容器 + HTTP 触发器 + 数据桶 `qtcloud-connect-provider`）与 `deploy-provider.yml`。
