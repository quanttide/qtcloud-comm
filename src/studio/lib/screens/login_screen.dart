import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/session.dart';

/// 登录页：账号密码换令牌，成功后由外壳切进工作台。
///
/// 消息、备忘与共识要登录才出——它们是数据面上的真东西，不登录不给。
class LoginScreen extends StatefulWidget {
  /// 构造登录页。
  const LoginScreen({super.key, required this.auth, required this.onLoggedIn});

  /// 身份云客户端。
  final AuthClient auth;

  /// 登录成功回调：带上 token 与登录身份名，由外壳决定往哪走。
  final void Function(String token, String username) onLoggedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    // 登录页打开就预热账号系统，把冷启动挡在提交之前。
    unawaited(widget.auth.warmUp());
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      final username = _username.text.trim();
      final token = await widget.auth.login(
        username: username,
        password: _password.text,
        onStatus: (status) {
          if (mounted) {
            setState(() => _status = status);
          }
        },
      );
      if (!mounted) {
        return;
      }
      setState(() => _status = null);
      widget.onLoggedIn(token, username);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _status = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('量潮沟通云工作台')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('登录后查看消息、备忘与共识', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        '消息、备忘与共识放在数据面上，登录后按你的账号给。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('login-username-field'),
                        controller: _username,
                        decoration: const InputDecoration(labelText: '用户名'),
                        autofillHints: const [AutofillHints.username],
                        validator: (value) =>
                            (value ?? '').trim().isEmpty ? '用户名不能为空' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('login-password-field'),
                        controller: _password,
                        decoration: const InputDecoration(labelText: '密码'),
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        validator: (value) =>
                            (value ?? '').isEmpty ? '密码不能为空' : null,
                      ),
                      if (_status != null) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_status!)),
                          ],
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontSize: 14,
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: _busy ? null : _login,
                        child: Text(_busy ? '登录中…' : '登录'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
