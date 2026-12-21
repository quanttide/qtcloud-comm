// Package config 集中读取 provider 的环境变量配置。
//
// 变量沿用部署侧既有命名（QTCLOUD_CONNECT_STORE_*、QTCLOUD_OSS_*、CONNECT_*），
// 驱动语义与 quanttide-core 的 storage 对齐：STORE_DRIVER 选驱动，STORE_PATH 随驱动
// 变——file 是目录，oss 是桶名；STORE_KEY 只在 oss 下有对象键前缀。
package config

import (
	"path/filepath"
	"strings"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"
	coreconfig "github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/config"
)

// DefaultStudioOrigin 是默认放行的 Studio 来源；localhost 由 httpx.CORS 固定放行。
const DefaultStudioOrigin = "https://studio.connect.cloud.quanttide.com"

// Config 是服务端全部配置。
type Config struct {
	ListenAddr string // 监听地址，形如 ":8000"

	// 持久化：file（本地与 CI）或 oss（生产）
	Driver string
	Path   string // file: 数据目录；oss: 桶名
	Key    string // oss: 对象键前缀

	// OSS 连接信息（仅 oss 驱动需要，QTCLOUD_OSS_* 前缀）
	OSSEndpoint        string
	OSSAccessKeyID     string
	OSSAccessKeySecret string

	// APIBaseURL 是 API 网关基址，派生身份云 <base>/qtcloud-auth。
	APIBaseURL string
	// AuthOff 关闭账号系统（仅本地联调）；关闭时写接口不鉴权。
	AuthOff bool

	// AllowedOrigins 是 CORS 白名单；为空时只放行 Studio 正式域名。
	AllowedOrigins []string
}

// Load 从环境变量加载配置，缺失时使用默认值。
func Load() *Config {
	env := coreconfig.OS()

	driver := strings.ToLower(strings.TrimSpace(env.String("QTCLOUD_CONNECT_STORE_DRIVER", "file")))
	if driver == "s3" {
		driver = "oss"
	}

	path := env.String("QTCLOUD_CONNECT_STORE_PATH", "")
	if path == "" {
		// 兼容老变量：DB_PATH 是 SQLite 时代的库文件路径，现在按所在目录落 JSON 集合。
		if legacy := env.String("DB_PATH", ""); legacy != "" {
			path = filepath.Dir(legacy)
		} else if driver == "file" {
			path = "data"
		}
	}

	return &Config{
		ListenAddr:         ":" + env.String("PORT", "8000"),
		Driver:             driver,
		Path:               path,
		Key:                env.String("QTCLOUD_CONNECT_STORE_KEY", ""),
		OSSEndpoint:        env.String("QTCLOUD_OSS_ENDPOINT", "oss-cn-hangzhou.aliyuncs.com"),
		OSSAccessKeyID:     env.String("QTCLOUD_OSS_ACCESS_KEY_ID", ""),
		OSSAccessKeySecret: env.String("QTCLOUD_OSS_ACCESS_KEY_SECRET", ""),
		APIBaseURL:         env.BaseURL("QTCLOUD_CONNECT_API_BASE_URL", "https://api.quanttide.com"),
		AuthOff:            !strings.EqualFold(env.String("QTCLOUD_CONNECT_AUTH", "off"), "on"),
		AllowedOrigins:     allowedOrigins(env.String("CONNECT_ALLOWED_ORIGINS", "")),
	}
}

// AuthBase 是身份云上游基址（qtcloud-auth，写入面鉴权用）。
func (c *Config) AuthBase() string { return identity.AuthBaseURL(c.APIBaseURL) }

// allowedOrigins 解析逗号分隔的来源白名单；为空时回落到 Studio 正式域名。
func allowedOrigins(raw string) []string {
	origins := make([]string, 0)
	for _, origin := range strings.Split(raw, ",") {
		if trimmed := strings.TrimSpace(origin); trimmed != "" {
			origins = append(origins, trimmed)
		}
	}
	if len(origins) == 0 {
		return []string{DefaultStudioOrigin}
	}
	return origins
}
