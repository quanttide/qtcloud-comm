output "fc_function_name" {
  description = "provider 的函数名"
  value       = alicloud_fcv3_function.this.function_name
}

output "fc_http_url" {
  description = "provider 的 FC HTTP 触发器公网地址（网关接入前的直连入口）"
  value       = try(alicloud_fcv3_trigger.http.http_trigger[0].url_internet, "尚未创建")
}

output "provider_data_bucket" {
  description = "provider 运行时数据桶"
  value       = alicloud_oss_bucket.data.bucket
}

output "api_gateway_routes" {
  description = "API 网关（传统网关组 qtcloud）审计记录：路由手动配置，不进 state"
  value       = ["/qtcloud-connect/healthz"]
}

output "studio_bucket" {
  description = "studio 静态产物桶"
  value       = alicloud_oss_bucket.studio.bucket
}

output "studio_cdn_domain" {
  description = "studio 的 CDN 域名"
  value       = alicloud_cdn_domain_new.studio.domain_name
}
