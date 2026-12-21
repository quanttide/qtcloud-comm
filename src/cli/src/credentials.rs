//! 令牌：身份云的命令行把它写在共享凭据文件里，这里只按身份云地址取。
//!
//! 写操作要登录；读不用。取不到令牌时不猜测、不静默降级——直接说清楚要登录。

use serde::Deserialize;
use std::collections::BTreeMap;
use std::fmt;
use std::path::PathBuf;

/// 凭据文件里的一条记录（只取令牌，别的字段这里用不上）。
#[derive(Debug, Deserialize)]
struct Entry {
    token: String,
}

/// 取令牌失败：带上文件路径与原因，别让人猜。
#[derive(Debug)]
pub struct CredentialError {
    pub path: String,
    pub reason: String,
}

impl fmt::Display for CredentialError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "取令牌失败：{}：{}", self.path, self.reason)
    }
}

/// 凭据文件路径，与身份云命令行共用：`QTCLOUD_CREDENTIALS` 优先，默认 `~/.config/quanttide/credentials.json`。
pub fn path() -> PathBuf {
    match std::env::var("QTCLOUD_CREDENTIALS") {
        Ok(custom) if !custom.is_empty() => PathBuf::from(custom),
        _ => {
            let home = std::env::var("HOME").unwrap_or_else(|_| ".".to_string());
            PathBuf::from(home).join(".config/quanttide/credentials.json")
        }
    }
}

/// 从凭据文本里取身份云地址那一节。
pub fn token_from_text(text: &str, issuer: &str) -> Option<String> {
    let entries: BTreeMap<String, Entry> = serde_json::from_str(text).ok()?;
    entries.get(issuer).map(|entry| entry.token.clone())
}

/// 取令牌；文件读不到、没有这一节都要说清是哪种，别让人猜。
pub fn token(issuer: &str) -> Result<String, CredentialError> {
    let path = path();
    let text = std::fs::read_to_string(&path).map_err(|err| CredentialError {
        path: path.display().to_string(),
        reason: format!("{err}，先跑 qtcloud-auth login 登录身份云"),
    })?;
    token_from_text(&text, issuer).ok_or_else(|| CredentialError {
        path: path.display().to_string(),
        reason: format!("没有 {issuer} 的令牌，先跑 qtcloud-auth login 登录身份云"),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn takes_token_by_issuer() {
        let text = r#"{"https://api.example.com/qtcloud-auth":{"token":"qtpat_abc"}}"#;
        assert_eq!(
            token_from_text(text, "https://api.example.com/qtcloud-auth"),
            Some("qtpat_abc".to_string())
        );
    }

    #[test]
    fn other_issuer_is_none() {
        let text = r#"{"https://other/qtcloud-auth":{"token":"x"}}"#;
        assert_eq!(
            token_from_text(text, "https://api.example.com/qtcloud-auth"),
            None
        );
    }

    #[test]
    fn broken_json_is_none() {
        assert_eq!(token_from_text("{", "issuer"), None);
    }

    #[test]
    fn reads_file_and_reports_missing_entry_or_file() {
        let dir = std::env::temp_dir().join(format!(
            "qtcloud-connect-credentials-{}",
            std::process::id()
        ));
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("credentials.json");
        std::fs::write(
            &file,
            r#"{"https://api.example.com/qtcloud-auth":{"token":"qtpat_abc"}}"#,
        )
        .unwrap();
        unsafe { std::env::set_var("QTCLOUD_CREDENTIALS", &file) };

        assert_eq!(
            token("https://api.example.com/qtcloud-auth").unwrap(),
            "qtpat_abc"
        );

        let missing_entry = token("https://other.example.com/qtcloud-auth").unwrap_err();
        assert!(
            missing_entry
                .to_string()
                .contains("https://other.example.com/qtcloud-auth")
        );
        assert!(missing_entry.to_string().contains("qtcloud-auth login"));

        unsafe { std::env::remove_var("QTCLOUD_CREDENTIALS") };
        std::fs::remove_dir_all(&dir).unwrap();

        let missing_file = token("issuer").unwrap_err();
        assert!(missing_file.to_string().contains("取令牌失败"));
        assert!(missing_file.to_string().contains("qtcloud-auth login"));
    }
}
