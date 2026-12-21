import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qtcloud_connect_studio/models/memo.dart';
import 'package:qtcloud_connect_studio/screens/memo_screen.dart';
import 'package:qtcloud_connect_studio/services/consensus_api.dart';

const _openMemo = Memo(
  id: 'memo-002',
  title: '上线节奏复盘',
  participants: ['user-yuanshu'],
  sourceMessageIds: ['msg-1'],
  createdAt: '2026-08-30T09:00:00Z',
  updatedAt: '2026-08-30T09:00:00Z',
);

const _settledMemo = Memo(
  id: 'memo-001',
  title: '支付超时处理方案',
  body: '采用方案一。',
  status: 'settled',
  consensusId: 'consensus-1',
  participants: ['user-laozhang'],
  settledAt: '2026-08-28T14:23:00Z',
  settledBy: 'user-xiaolin',
  createdAt: '2026-08-24T02:03:00Z',
  updatedAt: '2026-08-28T14:23:00Z',
);

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _buildScreen(_RecordingApiClient api, List<Memo> memos) {
  return MaterialApp(
    home: MemoScreen(
      apiClient: api,
      loadMemos: (_) async => memos,
      loadLineage: (memoId) async => MemoLineage(memoId: memoId),
    ),
  );
}

void main() {
  testWidgets('creating a memo sends the draft to the provider', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final api = _RecordingApiClient();
    await tester.pumpWidget(_buildScreen(api, const [_openMemo]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('新建备忘').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '支付超时处理方案');
    await tester.enterText(find.byType(TextFormField).at(2), 'user-a, user-b');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(api.calls, ['create:支付超时处理方案:user-a|user-b:']);
  });

  testWidgets('appending source messages sends message ids', (tester) async {
    _useDesktopSurface(tester);
    final api = _RecordingApiClient();
    await tester.pumpWidget(_buildScreen(api, const [_openMemo]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('追加来源'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'msg-9, msg-10');
    await tester.tap(find.text('追加'));
    await tester.pumpAndSettle();

    expect(api.calls, ['append:memo-002:msg-9|msg-10']);
  });

  testWidgets('settling a memo sends the conclusion and the decider', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final api = _RecordingApiClient();
    await tester.pumpWidget(_buildScreen(api, const [_openMemo]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('标记共识'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(2), 'user-xiaolin');
    await tester.tap(find.text('收口'));
    await tester.pumpAndSettle();

    expect(api.calls, ['settle:memo-002:user-xiaolin:上线节奏复盘']);
  });

  testWidgets('archiving a settled memo asks for confirmation', (tester) async {
    _useDesktopSurface(tester);
    final api = _RecordingApiClient();
    await tester.pumpWidget(_buildScreen(api, const [_settledMemo]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('归档'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('归档').last);
    await tester.pumpAndSettle();

    expect(api.calls, ['archive:memo-001']);
  });

  testWidgets('archived memos show no write actions', (tester) async {
    _useDesktopSurface(tester);
    final api = _RecordingApiClient();
    const archived = Memo(
      id: 'memo-003',
      title: '已归档的备忘',
      status: 'archived',
      createdAt: '2026-08-20T09:00:00Z',
      updatedAt: '2026-08-21T09:00:00Z',
    );
    await tester.pumpWidget(_buildScreen(api, const [archived]));
    await tester.pumpAndSettle();

    expect(find.text('已归档，全部字段只读。'), findsOneWidget);
    expect(find.text('标记共识'), findsNothing);
    expect(find.text('归档'), findsNothing);
  });
}

class _RecordingApiClient extends ConsensusApiClient {
  final List<String> calls = [];

  @override
  Future<Memo> createMemo({
    required String title,
    String body = '',
    List<String> participants = const [],
    List<String> sourceMessageIds = const [],
  }) async {
    calls.add(
      'create:$title:${participants.join('|')}:${sourceMessageIds.join('|')}',
    );
    return Memo(
      id: 'memo-new',
      title: title,
      body: body,
      participants: participants,
      sourceMessageIds: sourceMessageIds,
      createdAt: '2026-08-31T00:00:00Z',
      updatedAt: '2026-08-31T00:00:00Z',
    );
  }

  @override
  Future<Memo> appendMemoMessages({
    required String id,
    required List<String> messageIds,
  }) async {
    calls.add('append:$id:${messageIds.join('|')}');
    return _openMemo;
  }

  @override
  Future<Memo> settleMemo({
    required String id,
    required String settledBy,
    required String conclusionTitle,
    required String conclusionDescription,
    required List<String> participants,
    String body = '',
  }) async {
    calls.add('settle:$id:$settledBy:$conclusionTitle');
    return _settledMemo;
  }

  @override
  Future<Memo> archiveMemo({required String id}) async {
    calls.add('archive:$id');
    return _settledMemo;
  }
}
