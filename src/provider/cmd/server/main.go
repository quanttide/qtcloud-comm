// Command server 是量潮沟通云 provider 的服务端入口。
//
// 装配只剩四步：读配置 → 建存储与身份云客户端 → 注册路由与 CORS → 优雅启停。
// 持久化走 quanttide-core 的 storage：file 给本地与 CI，oss 给生产。
// 读接口公开，写接口一律要身份云凭据（QTCLOUD_CONNECT_API_BASE_URL 派生 /qtcloud-auth）。
package main

import (
	"context"
	"log"
	"os"
	"os/signal"
	"syscall"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"
	"github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/httpx"
	"github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/server"

	"github.com/quanttide/qtcloud-connect/provider/internal/config"
	"github.com/quanttide/qtcloud-connect/provider/internal/handler"
	"github.com/quanttide/qtcloud-connect/provider/internal/storage"
	"github.com/quanttide/qtcloud-connect/provider/internal/version"
)

func main() {
	cfg := config.Load()

	st, err := storage.New(storage.Config{
		Driver:          cfg.Driver,
		Path:            cfg.Path,
		Key:             cfg.Key,
		Endpoint:        cfg.OSSEndpoint,
		AccessKeyID:     cfg.OSSAccessKeyID,
		AccessKeySecret: cfg.OSSAccessKeySecret,
	})
	if err != nil {
		log.Fatalf("存储初始化失败：%v", err)
	}
	defer func() { _ = st.Close() }()

	// 写操作要认人：身份云基址由 API 网关基址派生，不另立一项配置。
	auth := identity.New(cfg.AuthBase())

	app := server.New()
	app.Use(httpx.CORS{AllowedOrigins: cfg.AllowedOrigins}.Middleware)
	app.Healthz(func() map[string]any {
		return map[string]any{
			"status":  "ok",
			"version": version.Version,
			"driver":  cfg.Driver,
		}
	})
	handler.Register(app.Mux, st, auth)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	log.Printf("qtcloud-connect-provider %s listening on %s (storage=%s)", version.Version, cfg.ListenAddr, cfg.Driver)
	if err := app.Run(ctx, cfg.ListenAddr); err != nil {
		log.Fatal(err)
	}
}
