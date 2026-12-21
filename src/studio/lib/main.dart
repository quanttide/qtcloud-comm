import 'package:flutter/material.dart';

import 'app.dart';

export 'app.dart' show QtCloudConnectApp;

/// provider 基址与身份云基址都由构建参数给定；缺了页面提示怎么配，不静默白屏。
const String _providerUrl = String.fromEnvironment(
  'QTCLOUD_CONNECT_PROVIDER_URL',
);
const String _authBaseUrl = String.fromEnvironment('QTCLOUD_AUTH_BASE_URL');

void main() {
  runApp(
    const QtCloudConnectApp(
      providerUrl: _providerUrl,
      authBaseUrl: _authBaseUrl,
    ),
  );
}
