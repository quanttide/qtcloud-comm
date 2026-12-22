import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qtcloud_connect_studio/models/message.dart';
import 'package:qtcloud_connect_studio/screens/message_screen.dart';

const _messages = [
  Message(
    id: 'msg-1',
    content: '支付失败的时候，用户应该能一键重试。',
    type: 'user',
    sender: 'alice',
    recipients: ['bob'],
    createdAt: '2026-08-24T01:17:00Z',
  ),
  Message(
    id: 'msg-2',
    content: '重试入口统一走支付网关。',
    type: 'agent',
    sender: 'bob',
    recipients: ['alice'],
    createdAt: '2026-08-24T01:20:00Z',
    updatedAt: '2026-08-24T01:21:00Z',
  ),
];

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('message screen renders list and selected detail', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MessageScreen(
          loadMessages: () async => _messages,
          loadMessage: (messageId) async =>
              _messages.firstWhere((message) => message.id == messageId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 条消息'), findsOneWidget);
    expect(find.text('支付失败的时候，用户应该能一键重试。'), findsWidgets);
    expect(find.text('消息详情'), findsOneWidget);
    expect(find.text('用户'), findsOneWidget);
    expect(find.text('msg-1'), findsOneWidget);
    expect(find.text('发送人'), findsOneWidget);
    expect(find.text('收件人'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('bob'), findsOneWidget);
  });

  testWidgets('selecting a message loads its detail', (tester) async {
    final requested = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MessageScreen(
          loadMessages: () async => _messages,
          loadMessage: (messageId) async {
            requested.add(messageId);
            return _messages.firstWhere((message) => message.id == messageId);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requested.first, 'msg-1');

    await tester.tap(find.text('重试入口统一走支付网关。'));
    await tester.pumpAndSettle();

    expect(requested.last, 'msg-2');
    expect(find.text('msg-2'), findsOneWidget);
    expect(find.text('智能体'), findsWidgets);
    expect(find.text('2026-08-24T01:21:00Z'), findsOneWidget);
  });

  testWidgets('composing a message sends content and recipients', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MessageScreen(
          loadMessages: () async => _messages,
          loadMessage: (messageId) async =>
              _messages.firstWhere((message) => message.id == messageId),
          sendMessage: ({required content, required recipients}) async {
            sent.add('$content:${recipients.join('|')}');
            return Message(
              id: 'msg-new',
              content: content,
              type: 'user',
              sender: 'alice',
              recipients: recipients,
              createdAt: '2026-08-24T02:00:00Z',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('发消息'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'bob, carol');
    await tester.enterText(find.byType(TextFormField).at(1), '今晚上线');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();

    expect(sent, ['今晚上线:bob|carol']);
  });

  testWidgets('empty message list points at sending or receiving', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MessageScreen(
          loadMessages: () async => const [],
          loadMessage: (_) async =>
              const Message(id: '', content: '', type: '', createdAt: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 条消息'), findsOneWidget);
    expect(find.text('还没有消息，发一条消息或等其他成员发来消息。'), findsOneWidget);
    expect(find.text('在左侧选择一条消息查看详情。'), findsOneWidget);
  });
}
