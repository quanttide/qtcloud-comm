//! 量潮沟通云命令行工具：共识操作与发送通道。

mod credentials;

use std::process::ExitCode;

use clap::{Parser, Subcommand};
use qtcloud_connect_cli::{DEFAULT_AUTH_URL, DEFAULT_PROVIDER_URL, consensus, mail, notice};

/// 数据面地址：`--provider` / `QTCLOUD_CONNECT_PROVIDER_URL` 优先，默认生产网关。
fn provider_url(explicit: Option<&str>) -> String {
    explicit
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(DEFAULT_PROVIDER_URL)
        .trim_end_matches('/')
        .to_string()
}

/// 身份云地址：`--auth` / `QTCLOUD_CONNECT_AUTH_URL` 优先，须与登录时用的地址一致。
fn auth_url(explicit: Option<&str>) -> String {
    explicit
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(DEFAULT_AUTH_URL)
        .trim_end_matches('/')
        .to_string()
}

#[derive(Subcommand)]
enum Commands {
    /// 共识：创建、查询、更新、确认和废弃
    Consensus(consensus::ConsensusArgs),
    /// 发送飞书群通知并 @ 指定成员
    Notice(notice::NoticeArgs),
    /// 邮件：发送/模板/日志（发送通道；招聘话术见 qtrecurit CLI）
    Mail(mail::MailArgs),
}

#[derive(Parser)]
#[command(name = "qtcloud-connect", version, about = "QtCloud Connect CLI")]
struct Cli {
    /// 数据面地址（provider），默认生产网关
    #[arg(long, global = true, env = "QTCLOUD_CONNECT_PROVIDER_URL")]
    provider: Option<String>,

    /// 令牌所属的身份云地址，须与登录时用的地址一致
    #[arg(long, global = true, env = "QTCLOUD_CONNECT_AUTH_URL")]
    auth: Option<String>,

    #[command(subcommand)]
    command: Option<Commands>,
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let provider = provider_url(cli.provider.as_deref());
    let issuer = auth_url(cli.auth.as_deref());

    let needs_token = matches!(
        &cli.command,
        Some(Commands::Consensus(args)) if consensus::needs_token(&args.command)
    );
    let token = if needs_token {
        match credentials::token(&issuer) {
            Ok(token) => Some(token),
            Err(error) => {
                eprintln!("{error}");
                return ExitCode::FAILURE;
            }
        }
    } else {
        None
    };

    match &cli.command {
        Some(Commands::Consensus(args)) => consensus::run(args, &provider, token.as_deref()),
        Some(Commands::Notice(args)) => notice::run(args),
        Some(Commands::Mail(args)) => mail::run(args),
        None => {}
    }
    ExitCode::SUCCESS
}

#[cfg(test)]
mod tests {
    use super::*;
    use clap::Parser;
    use qtcloud_connect_cli::consensus::{
        ConsensusCommand, CreateConsensusArgs, ListConsensusArgs, ShowConsensusArgs,
        StatusConsensusArgs,
    };

    #[test]
    fn reads_need_no_token() {
        let list = ConsensusCommand::List(ListConsensusArgs {
            page: 1,
            page_size: 20,
        });
        let show = ConsensusCommand::Show(ShowConsensusArgs {
            id: "x".to_string(),
        });
        assert!(!consensus::needs_token(&list));
        assert!(!consensus::needs_token(&show));
    }

    #[test]
    fn writes_need_token() {
        let create = ConsensusCommand::Create(CreateConsensusArgs {
            title: "共识".to_string(),
            description: None,
        });
        let confirm = ConsensusCommand::Confirm(StatusConsensusArgs {
            id: "x".to_string(),
        });
        let deprecate = ConsensusCommand::Deprecate(StatusConsensusArgs {
            id: "x".to_string(),
        });
        assert!(consensus::needs_token(&create));
        assert!(consensus::needs_token(&confirm));
        assert!(consensus::needs_token(&deprecate));
    }

    #[test]
    fn provider_defaults_to_gateway() {
        assert_eq!(
            provider_url(None),
            "https://api.quanttide.com/qtcloud-connect"
        );
        assert_eq!(
            provider_url(Some("http://localhost:8000/")),
            "http://localhost:8000"
        );
        assert_eq!(provider_url(Some("  ")), DEFAULT_PROVIDER_URL);
    }

    #[test]
    fn auth_defaults_to_identity_gateway() {
        assert_eq!(auth_url(None), "https://api.quanttide.com/qtcloud-auth");
        assert_eq!(
            auth_url(Some("https://auth.example/qtcloud-auth/")),
            "https://auth.example/qtcloud-auth"
        );
    }

    #[test]
    fn cli_parses_global_provider_and_auth() {
        let cli = Cli::try_parse_from([
            "qtcloud-connect",
            "--provider",
            "http://localhost:8000",
            "--auth",
            "https://auth.example/qtcloud-auth",
            "consensus",
            "list",
        ])
        .unwrap();
        assert_eq!(cli.provider.as_deref(), Some("http://localhost:8000"));
        assert_eq!(
            cli.auth.as_deref(),
            Some("https://auth.example/qtcloud-auth")
        );
        assert!(matches!(cli.command, Some(Commands::Consensus(_))));
    }
}
