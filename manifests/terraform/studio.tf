# ============================================================
# studio（qtcloud-connect 工作台，studio.connect.cloud.quanttide.com）
#
# 部署链路（.github/workflows/release-studio.yml）：
#   studio/* tag → Actions（flutter build web + ossutil cp）→ 本桶 → CDN
#
# 证书：studio.connect.cloud.quanttide.com 是四层子域，*.cloud.quanttide.com
# 泛域名不覆盖，须 acme.sh 单域名证书；续期绑定脚本
# ~/.acme.sh/deploy-cdn-cert-connect-cloud-studio.sh。
# ============================================================

resource "alicloud_oss_bucket" "studio" {
  bucket = var.studio_bucket_name

  website {
    index_document = "index.html"
    error_document = "index.html"
  }

  tags = {
    project     = var.project
    environment = var.environment
  }
}

# 静态站直读对象：CDN 以 oss 源站类型匿名拉取，桶必须公共读。
# 顺序有硬约束：BPA 还开着时设公共读会报「Put public bucket acl is not allowed」，
# 所以 depends_on 公共访问块先关。
resource "alicloud_oss_bucket_acl" "studio" {
  bucket = alicloud_oss_bucket.studio.bucket
  acl    = "public-read"

  depends_on = [alicloud_oss_bucket_public_access_block.studio]
}

resource "alicloud_oss_bucket_public_access_block" "studio" {
  bucket              = alicloud_oss_bucket.studio.bucket
  block_public_access = false
}

resource "alicloud_cdn_domain_new" "studio" {
  domain_name = var.studio_cdn_domain
  cdn_type    = "web"
  scope       = "global"

  sources {
    type     = "oss"
    content  = format("%s.%s", alicloud_oss_bucket.studio.bucket, alicloud_oss_bucket.studio.extranet_endpoint)
    port     = 80
    priority = 20
  }
}

resource "alicloud_cdn_domain_config" "studio_https_force" {
  domain_name   = alicloud_cdn_domain_new.studio.domain_name
  function_name = "https_force"
  function_args {
    arg_name  = "enable"
    arg_value = "on"
  }
}

resource "alicloud_alidns_record" "studio" {
  domain_name = "quanttide.com"
  rr          = "studio.connect.cloud"
  type        = "CNAME"
  value       = alicloud_cdn_domain_new.studio.cname
  ttl         = 600
}
