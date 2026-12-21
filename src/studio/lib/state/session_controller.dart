import 'package:flutter/foundation.dart';

/// 登录态：保存令牌、身份名与是否已登录，登录动作仍由登录页驱动。
///
/// 外壳订阅它来切换登录页与导航外壳；数据面客户端按令牌建一次，
/// 重建外壳时不再换实例。
class SessionController extends ChangeNotifier {
  String? _token;
  String _name = '';

  /// 当前令牌；未登录为 null。
  String? get token => _token;

  /// 登录身份名（登录时用的用户名）。
  String get name => _name;

  /// 是否已登录。
  bool get signedIn => _token != null;

  /// 记下登录拿到的令牌与身份名。
  void signIn(String token, {String name = ''}) {
    if (_token == token && _name == name) {
      return;
    }
    _token = token;
    _name = name;
    notifyListeners();
  }

  /// 退出登录。
  void signOut() {
    if (_token == null && _name.isEmpty) {
      return;
    }
    _token = null;
    _name = '';
    notifyListeners();
  }
}
