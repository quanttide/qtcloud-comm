package main

import (
	"log"
	"net/http"
	"os"
	"path/filepath"

	"github.com/quanttide/qtcloud-connect/provider/internal/handler"
	"github.com/quanttide/qtcloud-connect/provider/internal/store"
)

func main() {
	// 存储：file 给本地与 CI，oss 给生产（凭证走 QTCLOUD_OSS_*）
	cfg := store.Config{
		Driver: os.Getenv("QTCLOUD_CONNECT_STORE_DRIVER"),
		Path:   os.Getenv("QTCLOUD_CONNECT_STORE_PATH"),
		Key:    os.Getenv("QTCLOUD_CONNECT_STORE_KEY"),
	}
	if cfg.Path == "" {
		// 兼容老变量：DB_PATH 是 SQLite 时代的库文件路径，现在按所在目录落 JSON 集合
		if legacy := os.Getenv("DB_PATH"); legacy != "" {
			cfg.Path = filepath.Dir(legacy)
		}
	}

	// 初始化存储
	store, err := store.New(cfg)
	if err != nil {
		log.Fatalf("Failed to initialize storage: %v", err)
	}
	defer store.Close()

	// 创建路由器
	router := handler.NewRouter(store)

	// 获取端口
	port := os.Getenv("PORT")
	if port == "" {
		port = "8000"
	}

	// 启动服务器
	log.Printf("Starting server on port %s", port)
	if err := http.ListenAndServe(":"+port, router); err != nil {
		log.Fatalf("Failed to start server: %v", err)
	}
}
