import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qtcloud_connect_studio/models/consensus.dart';
import 'package:qtcloud_connect_studio/models/memo.dart';
import 'package:qtcloud_connect_studio/screens/memo_screen.dart';

const _settledMemo = Memo(
  id: 'memo-001',
  title: '支付超时处理方案',
  body: '根据团队讨论共识，支付超时处理采用方案一。',
  status: 'settled',
  consensusId: 'consensus-1',
  participants: ['user-laozhang', 'user-xiaolin', 'user-amei'],
  sourceMessageIds: ['msg-20260824091701'],
  settledAt: '2026-08-28T14:23:00Z',
  settledBy: 'user-xiaolin',
  createdAt: '2026-08-24T02:03:00Z',
  updatedAt: '2026-08-28T14:23:00Z',
);

const _openMemo = Memo(
  id: 'memo-002',
  title: '上线节奏复盘',
  participants: ['user-yuanshu'],
  createdAt: '2026-08-30T09:00:00Z',
  updatedAt: '2026-08-30T09:00:00Z',
);

const _settledLineage = MemoLineage(
  memoId: 'memo-001',
  sourceMessages: [
    Message(
      id: 'msg-20260824091701',
      content: '支付失败的时候，用户应该能一键重试。',
      type: 'user',
      createdAt: '2026-08-24T01:17:00Z',
    ),
  ],
  consensus: Consensus(
    id: 'consensus-1',
    title: '支付超时处理采用方案一',
    description: '方案一改动小、风险可控，团队一致同意采用。',
    status: 'confirmed',
    createdAt: '2026-08-28T14:23:00Z',
    updatedAt: '2026-08-28T14:23:00Z',
  ),
  settledAt: '2026-08-28T14:23:00Z',
  settledBy: 'user-xiaolin',
);

void main() {
  testWidgets('memo screen renders list, detail and lineage', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MemoScreen(
          loadMemos: (_) async => const [_settledMemo, _openMemo],
          loadLineage: (_) async => _settledLineage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 条备忘'), findsOneWidget);
    expect(find.text('上线节奏复盘'), findsOneWidget);
    expect(find.text('根据团队讨论共识，支付超时处理采用方案一。'), findsOneWidget);
    expect(find.text('认下的共识：支付超时处理采用方案一'), findsOneWidget);
    expect(find.text('支付失败的时候，用户应该能一键重试。'), findsOneWidget);
    expect(find.text('拍板人'), findsOneWidget);
    expect(find.text('已确认'), findsOneWidget);
  });

  testWidgets('memo screen loads lineage for the selected memo', (
    tester,
  ) async {
    final requested = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MemoScreen(
          loadMemos: (_) async => const [_settledMemo, _openMemo],
          loadLineage: (memoId) async {
            requested.add(memoId);
            return memoId == 'memo-001'
                ? _settledLineage
                : const MemoLineage(memoId: 'memo-002');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requested.first, 'memo-001');

    await tester.tap(find.text('上线节奏复盘'));
    await tester.pumpAndSettle();

    expect(requested.last, 'memo-002');
    expect(find.text('尚未收口，暂无可追溯结论。'), findsOneWidget);
  });

  testWidgets('status filter reloads memos with the chosen status', (
    tester,
  ) async {
    final requestedStatuses = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MemoScreen(
          loadMemos: (status) async {
            requestedStatuses.add(status);
            if (status == 'settled') {
              return const [_settledMemo];
            }
            return const [_settledMemo, _openMemo];
          },
          loadLineage: (_) async => _settledLineage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestedStatuses, [null]);

    await tester.tap(find.text('全部状态'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已收口').last);
    await tester.pumpAndSettle();

    expect(requestedStatuses.last, 'settled');
    expect(find.text('1 条备忘'), findsOneWidget);
    expect(find.text('上线节奏复盘'), findsNothing);
  });

  testWidgets('empty memo list points at the provider', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MemoScreen(
          loadMemos: (_) async => const [],
          loadLineage: (_) async => const MemoLineage(memoId: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 条备忘'), findsOneWidget);
    expect(find.text('还没有备忘，用 CLI 或 API 创建后刷新。'), findsOneWidget);
    expect(find.text('在左侧选择一条备忘查看收口详情。'), findsOneWidget);
  });
}
