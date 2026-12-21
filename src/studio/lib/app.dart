import 'package:flutter/material.dart';

import 'auth/session.dart';
import 'screens/consensus_traceability_screen.dart';
import 'screens/login_screen.dart';
import 'screens/memo_screen.dart';
import 'screens/message_screen.dart';
import 'screens/studio_home_shell.dart';
import 'services/consensus_api.dart';
import 'state/session_controller.dart';

/// 量潮沟通云工作台外壳：地址齐了先登录，登录后进消息、备忘与共识；缺配置先提示怎么配。
class QtCloudConnectApp extends StatefulWidget {
  /// 构造外壳。
  const QtCloudConnectApp({
    super.key,
    this.providerUrl = '',
    this.authBaseUrl = '',
    this.authClient,
  });

  /// provider 基址；空串表示未配置。
  final String providerUrl;

  /// 身份云基址；空串表示未配置。工作台要登录才出。
  final String authBaseUrl;

  /// 身份云客户端；测试注入用，不传按 [authBaseUrl] 建。
  final AuthClient? authClient;

  @override
  State<QtCloudConnectApp> createState() => _QtCloudConnectAppState();
}

class _QtCloudConnectAppState extends State<QtCloudConnectApp> {
  final SessionController _session = SessionController();
  ConsensusApiClient? _api;
  late final AuthClient _auth =
      widget.authClient ?? AuthClient(baseUrl: widget.authBaseUrl.trim());

  @override
  void initState() {
    super.initState();
    _session.addListener(_syncApi);
  }

  @override
  void dispose() {
    _session.removeListener(_syncApi);
    _session.dispose();
    super.dispose();
  }

  /// 令牌变了才换数据面客户端：一次登录建一次，页面换次不换实例。
  void _syncApi() {
    final token = _session.token;
    if (token == null) {
      _api = null;
      return;
    }
    _api = ConsensusApiClient(
      endpoint: widget.providerUrl.trim(),
      token: token,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '量潮沟通云工作台',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: _home(),
    );
  }

  Widget _home() {
    final provider = widget.providerUrl.trim();
    final auth = widget.authBaseUrl.trim();
    if (provider.isEmpty || auth.isEmpty) {
      return const _NotConfigured();
    }
    return AnimatedBuilder(
      animation: _session,
      builder: (context, _) {
        if (!_session.signedIn) {
          return LoginScreen(
            auth: _auth,
            onLoggedIn: (token, username) =>
                _session.signIn(token, name: username),
          );
        }
        final api = _api;
        if (api == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return StudioHomeShell(
          messageScreen: MessageScreen(apiClient: api),
          memoScreen: MemoScreen(apiClient: api),
          consensusScreen: ConsensusTraceabilityScreen(apiClient: api),
        );
      },
    );
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('量潮沟通云工作台')),
      body: const Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          '未配置地址：provider 与身份云都要给。\n\n'
          '运行时传入：\n'
          'flutter run -d chrome \\\n'
          '  --dart-define=QTCLOUD_CONNECT_PROVIDER_URL=https://api.quanttide.com/qtcloud-connect \\\n'
          '  --dart-define=QTCLOUD_AUTH_BASE_URL=https://api.quanttide.com/qtcloud-auth\n\n'
          'Web 构建同样用 --dart-define 注入。',
        ),
      ),
    );
  }
}
