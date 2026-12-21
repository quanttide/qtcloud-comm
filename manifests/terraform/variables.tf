variable "region" {
  description = "阿里云地域"
  type        = string
  default     = "cn-hangzhou"
}

variable "project" {
  description = "项目名（资源命名前缀）"
  type        = string
  default     = "qtcloud-connect"
}

variable "environment" {
  description = "环境：dev / prod"
  type        = string
  default     = "prod"
}

variable "image" {
  description = "provider 的 FC 容器镜像（ACR 地址）。由 CI 注入，实例地址属敏感信息不写默认值"
  type        = string
}

variable "fc_memory" {
  description = "函数内存（MB）"
  type        = number
  default     = 512
}

variable "fc_timeout" {
  description = "函数超时（秒）"
  type        = number
  default     = 60
}

variable "oss_data_bucket" {
  description = "provider 运行时数据桶（私有；messages/consensuses/共识图等集合落在对象里）"
  type        = string
  default     = "qtcloud-connect-provider"
}

variable "oss_endpoint" {
  description = "provider 运行时 OSS 接入点（FC 环境变量 QTCLOUD_OSS_ENDPOINT）"
  type        = string
  default     = "oss-cn-hangzhou.aliyuncs.com"
}

variable "oss_access_key_id" {
  description = "provider 访问数据桶的 AccessKey ID（注入 FC 环境变量 QTCLOUD_OSS_ACCESS_KEY_ID；会明文落 tfstate，后续换角色注入）"
  type        = string
  sensitive   = true
}

variable "oss_access_key_secret" {
  description = "provider 访问数据桶的 AccessKey Secret（注入 FC 环境变量 QTCLOUD_OSS_ACCESS_KEY_SECRET；会明文落 tfstate）"
  type        = string
  sensitive   = true
}

variable "connect_auth" {
  description = "写入面是否要求登录（QTCLOUD_CONNECT_AUTH）：on 需登录用户，off 不鉴权（仅本地联调）"
  type        = string
  default     = "off"
}

variable "connect_api_base_url" {
  description = "API 网关基址（QTCLOUD_CONNECT_API_BASE_URL），派生身份云 <base>/qtcloud-auth"
  type        = string
  default     = "https://api.quanttide.com"
}

variable "connect_allowed_origins" {
  description = "允许的跨域来源（CONNECT_ALLOWED_ORIGINS，逗号分隔）；留空表示不开启 CORS"
  type        = string
  default     = ""
}

variable "studio_bucket_name" {
  description = "studio 部署的 OSS 桶名（与 .github/workflows/release-studio.yml 保持一致）"
  type        = string
  default     = "qtcloud-connect-studio"
}

variable "studio_cdn_domain" {
  description = "studio CDN 加速域名（工作台访问地址）"
  type        = string
  default     = "studio.connect.cloud.quanttide.com"
}
