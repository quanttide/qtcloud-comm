// Command server 是量潮沟通云 provider 的服务端入口。
//
// 装配只剩四步：读配置 → 建存储与身份云客户端 → 注册路由与 CORS → 优雅启停。
// 持久化走 quanttide-core 的 storage：file 给本地与 CI，oss 给生产。
// 读接口公开，写接口需登录用户（QTCLOUD_CONNECT_AUTH=off 时写入也不鉴权，仅限本地联调）。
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
	if cfg.AuthOff {
		log.Printf("警告：账号系统未启用（QTCLOUD_CONNECT_AUTH=off），写入不鉴权，仅限本地联调")
	}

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

	var auth *identity.Client
	if !cfg.AuthOff {
		auth = identity.New(cfg.AuthBase())
	}

	app := server.New()
	app.Use(httpx.CORS{AllowedOrigins: cfg.AllowedOrigins}.Middleware)
	app.Healthz(func() map[string]any {
		return map[string]any{
			"status":  "ok",
			"version": version.Version,
			"driver":  cfg.Driver,
		}
	})
	handler.Register(app.Mux, st, auth, cfg.AuthOff)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	log.Printf("qtcloud-connect-provider %s listening on %s (storage=%s)", version.Version, cfg.ListenAddr, cfg.Driver)
	if err := app.Run(ctx, cfg.ListenAddr); err != nil {
		log.Fatal(err)
	}
}
