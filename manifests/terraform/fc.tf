# ============================================================
# provider（qtcloud-connect 消息/共识/共识图数据面）—— 阿里云 FC 3.0 容器部署
#
# 持久化走对象存储驱动：QTCLOUD_CONNECT_STORE_DRIVER=oss、_STORE_PATH=桶名、_STORE_KEY=键前缀。
# 驱动来自 quanttide-core 的 storage（src/provider/internal/storage）：一个集合一个对象，整集合覆盖写。
# 凭证按案例集约定经 QTCLOUD_OSS_* 注入（静态 AK/SK 会明文落 tfstate，注释写明）。
# ============================================================

# FC 默认角色：函数执行身份
resource "alicloud_ram_role" "fc" {
  role_name = "${local.app_name_prefix}-fc"
  assume_role_policy_document = jsonencode({
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = ["fc.aliyuncs.com"] }
    }]
    Version = "1"
  })
  description = "Function Compute 默认角色（qtcloud-connect provider）"
}

# provider 运行时数据桶：消息、共识、共识图的正本
resource "alicloud_oss_bucket" "data" {
  bucket = var.oss_data_bucket

  tags = {
    project     = var.project
    environment = var.environment
  }
}

# 桶私有：读写在 FC 内完成，不对外直连
resource "alicloud_oss_bucket_acl" "data" {
  bucket = alicloud_oss_bucket.data.bucket
  acl    = "private"
}

resource "alicloud_fcv3_function" "this" {
  function_name   = local.app_name_prefix
  description     = "qtcloud-connect 消息与共识数据面（OSS 持久化）"
  runtime         = "custom-container"
  handler         = "index.handler"
  cpu             = 0.5
  memory_size     = var.fc_memory
  disk_size       = 512
  timeout         = var.fc_timeout
  internet_access = true
  role            = alicloud_ram_role.fc.arn

  custom_container_config {
    image = var.image
    port  = 8000
  }

  environment_variables = {
    PORT                          = "8000"
    QTCLOUD_CONNECT_STORE_DRIVER  = "oss"
    QTCLOUD_CONNECT_STORE_PATH    = alicloud_oss_bucket.data.bucket
    QTCLOUD_CONNECT_STORE_KEY     = "qtcloud-connect"
    QTCLOUD_CONNECT_AUTH          = var.connect_auth
    QTCLOUD_CONNECT_API_BASE_URL  = var.connect_api_base_url
    CONNECT_ALLOWED_ORIGINS       = var.connect_allowed_origins
    QTCLOUD_OSS_ENDPOINT          = var.oss_endpoint
    QTCLOUD_OSS_ACCESS_KEY_ID     = var.oss_access_key_id
    QTCLOUD_OSS_ACCESS_KEY_SECRET = var.oss_access_key_secret
  }

  tags = {
    project     = var.project
    environment = var.environment
  }
}

# HTTP 触发器：网关接入前的直连入口
resource "alicloud_fcv3_trigger" "http" {
  function_name = alicloud_fcv3_function.this.function_name
  trigger_name  = "http"
  trigger_type  = "http"
  qualifier     = "LATEST"
  trigger_config = jsonencode({
    authType = "anonymous"
    methods  = ["GET", "POST", "PUT", "DELETE", "HEAD", "OPTIONS"]
  })
}
