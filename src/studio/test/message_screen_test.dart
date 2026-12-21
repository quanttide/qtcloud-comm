import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qtcloud_connect_studio/models/message.dart';
import 'package:qtcloud_connect_studio/screens/message_screen.dart';

const _messages = [
  Message(
    id: 'msg-1',
    content: '支付失败的时候，用户应该能一键重试。',
    type: 'user',
    createdAt: '2026-08-24T01:17:00Z',
  ),
  Message(
    id: 'msg-2',
    content: '重试入口统一走支付网关。',
    type: 'agent',
    createdAt: '2026-08-24T01:20:00Z',
    updatedAt: '2026-08-24T01:21:00Z',
  ),
];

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

  testWidgets('empty message list points at ingestion', (tester) async {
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
    expect(find.text('还没有消息，消息由适配层摄取后出现在这里。'), findsOneWidget);
    expect(find.text('在左侧选择一条消息查看详情。'), findsOneWidget);
  });
}
