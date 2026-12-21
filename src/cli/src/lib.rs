pub mod chat;
pub mod cli_config;
pub mod config;
pub mod consensus;
pub mod email;
pub mod extract;
pub mod mail;
pub mod notice;
pub mod report;

/// 数据面默认地址：生产网关。
pub const DEFAULT_PROVIDER_URL: &str = "https://api.quanttide.com/qtcloud-connect";

/// 身份云默认地址：生产网关（共享凭据按它分节）。
pub const DEFAULT_AUTH_URL: &str = "https://api.quanttide.com/qtcloud-auth";
