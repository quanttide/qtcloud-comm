import 'package:flutter/material.dart';

import '../models/memo.dart';
import '../services/consensus_api.dart';

typedef MemoLoader = Future<List<Memo>> Function(String? status);
typedef MemoLineageLoader = Future<MemoLineage> Function(String memoId);

const _allStatuses = 'all';

class MemoScreen extends StatefulWidget {
  const MemoScreen({
    super.key,
    this.loadMemos,
    this.loadLineage,
    this.apiClient,
  });

  final MemoLoader? loadMemos;
  final MemoLineageLoader? loadLineage;
  final ConsensusApiClient? apiClient;

  @override
  State<MemoScreen> createState() => _MemoScreenState();
}

class _MemoScreenState extends State<MemoScreen> {
  late final ConsensusApiClient _apiClient;
  Future<List<Memo>>? _memosFuture;
  Future<MemoLineage>? _lineageFuture;
  String _statusFilter = _allStatuses;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? ConsensusApiClient();
    _startLoad();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(theme),
          Expanded(
            child: FutureBuilder<List<Memo>>(
              future: _memosFuture,
              builder: (context, snapshot) {
                final memos = snapshot.data ?? const <Memo>[];
                final isLoading =
                    snapshot.connectionState == ConnectionState.waiting;
                final error = snapshot.error;
                final selected = memos
                    .where((memo) => memo.id == _selectedId)
                    .firstOrNull;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (error != null)
                      _MemoErrorBanner(
                        error: error,
                        onRetry: () => setState(_startLoad),
                      ),
                    if (isLoading) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final list = _MemoList(
                            memos: memos,
                            selectedId: _selectedId,
                            onSelect: _select,
                            onRefresh: () => setState(_startLoad),
                          );
                          final detail = _MemoDetail(
                            memo: selected,
                            lineageFuture: selected == null
                                ? null
                                : _lineageFuture,
                          );
                          if (constraints.maxWidth < 900) {
                            return ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                SizedBox(height: 420, child: list),
                                const SizedBox(height: 16),
                                SizedBox(height: 520, child: detail),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              SizedBox(width: 360, child: list),
                              const VerticalDivider(width: 1),
                              Expanded(child: detail),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '备忘',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '一次沟通的收口记录：谁在什么时间、基于哪些消息、认下了什么。',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          DropdownButton<String>(
            value: _statusFilter,
            borderRadius: BorderRadius.circular(8),
            items: const [
              DropdownMenuItem(value: _allStatuses, child: Text('全部状态')),
              DropdownMenuItem(value: 'open', child: Text('进行中')),
              DropdownMenuItem(value: 'settled', child: Text('已收口')),
              DropdownMenuItem(value: 'archived', child: Text('已归档')),
            ],
            onChanged: (value) {
              if (value != null) {
                _selectStatus(value);
              }
            },
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: () => setState(_startLoad),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  String? get _statusQuery =>
      _statusFilter == _allStatuses ? null : _statusFilter;

  void _startLoad() {
    final future = _loadMemos(_statusQuery);
    _memosFuture = future;
    _lineageFuture = null;
    _syncSelection(future);
  }

  Future<List<Memo>> _loadMemos(String? status) {
    final loader = widget.loadMemos;
    if (loader != null) {
      return loader(status);
    }
    return _apiClient.listMemos(status: status);
  }

  Future<MemoLineage> _loadLineage(String memoId) {
    final loader = widget.loadLineage;
    if (loader != null) {
      return loader(memoId);
    }
    return _apiClient.memoLineage(memoId);
  }

  Future<void> _syncSelection(Future<List<Memo>> future) async {
    try {
      final memos = await future;
      if (!mounted || !identical(future, _memosFuture)) {
        return;
      }
      setState(() {
        final stillSelected = memos
            .where((memo) => memo.id == _selectedId)
            .firstOrNull;
        if (stillSelected == null) {
          _selectedId = memos.isEmpty ? null : memos.first.id;
        }
        _lineageFuture = _selectedId == null
            ? null
            : _loadLineage(_selectedId!);
      });
    } catch (_) {
      // 列表加载失败由 FutureBuilder 展示，这里只保持当前选中态。
    }
  }

  void _selectStatus(String status) {
    setState(() {
      _statusFilter = status;
      _selectedId = null;
      _lineageFuture = null;
      final future = _loadMemos(_statusQuery);
      _memosFuture = future;
      _syncSelection(future);
    });
  }

  void _select(String memoId) {
    if (memoId == _selectedId && _lineageFuture != null) {
      return;
    }
    setState(() {
      _selectedId = memoId;
      _lineageFuture = _loadLineage(memoId);
    });
  }
}

class _MemoList extends StatelessWidget {
  const _MemoList({
    required this.memos,
    required this.selectedId,
    required this.onSelect,
    required this.onRefresh,
  });

  final List<Memo> memos;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Text(
            '${memos.length} 条备忘',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: memos.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '还没有备忘，用 CLI 或 API 创建后刷新。',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: onRefresh,
                          child: const Text('刷新'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: memos.length,
                  itemBuilder: (context, index) {
                    final memo = memos[index];
                    return _MemoListTile(
                      memo: memo,
                      selected: memo.id == selectedId,
                      onTap: () => onSelect(memo.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MemoListTile extends StatelessWidget {
  const _MemoListTile({
    required this.memo,
    required this.selected,
    required this.onTap,
  });

  final Memo memo;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.secondaryContainer
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      memo.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(status: memo.status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${memo.participants.length} 人 · '
                '${memo.sourceMessageIds.length} 条来源消息',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '更新于 ${memo.updatedAt}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemoDetail extends StatelessWidget {
  const _MemoDetail({required this.memo, required this.lineageFuture});

  final Memo? memo;
  final Future<MemoLineage>? lineageFuture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final memo = this.memo;
    if (memo == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        child: Align(
          alignment: Alignment.topLeft,
          child: Text(
            '在左侧选择一条备忘查看收口详情。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  memo.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _StatusPill(status: memo.status),
            ],
          ),
          const SizedBox(height: 16),
          _DetailRow(label: '备忘 ID', value: memo.id),
          _DetailRow(label: '创建时间', value: memo.createdAt),
          _DetailRow(label: '更新时间', value: memo.updatedAt),
          const SizedBox(height: 12),
          Text('结论正文', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            memo.body.isEmpty ? '结论正文尚未填写，收口前可继续补充。' : memo.body,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          Text('参与人', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (memo.participants.isEmpty)
            Text(
              '尚未记录参与人。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final participant in memo.participants)
                  Chip(label: Text(participant)),
              ],
            ),
          const SizedBox(height: 20),
          Text('收口信息', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (memo.settledAt == null && memo.settledBy == null)
            Text(
              '尚未标记共识。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else ...[
            _DetailRow(label: '拍板人', value: memo.settledBy ?? '未记录'),
            _DetailRow(label: '收口时间', value: memo.settledAt ?? '未记录'),
          ],
          const SizedBox(height: 20),
          Text('血缘', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _buildLineage(theme),
        ],
      ),
    );
  }

  Widget _buildLineage(ThemeData theme) {
    final future = lineageFuture;
    if (future == null) {
      return Text(
        '血缘尚未加载。',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return FutureBuilder<MemoLineage>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator(minHeight: 2);
        }
        if (snapshot.hasError) {
          return Text(
            '血缘加载失败：${snapshot.error}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          );
        }
        final lineage = snapshot.data;
        if (lineage == null) {
          return Text(
            '暂无血缘数据。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
        }
        return _LineageView(lineage: lineage);
      },
    );
  }
}

class _LineageView extends StatelessWidget {
  const _LineageView({required this.lineage});

  final MemoLineage lineage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final consensus = lineage.consensus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (consensus == null)
          Text(
            '尚未收口，暂无可追溯结论。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '认下的共识：${consensus.title}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(status: consensus.status),
            ],
          ),
          if (consensus.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(consensus.description, style: theme.textTheme.bodyMedium),
          ],
        ],
        const SizedBox(height: 16),
        Text('来源消息', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        if (lineage.sourceMessages.isEmpty)
          Text(
            '尚未追加来源消息。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final message in lineage.sourceMessages)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${message.id} · ${message.type}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(message.content, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  static const _labels = <String, String>{
    'open': '进行中',
    'settled': '已收口',
    'archived': '已归档',
    'proposed': '提议中',
    'confirmed': '已确认',
    'deprecated': '已废弃',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = switch (status) {
      'open' || 'proposed' => scheme.primaryContainer,
      'settled' || 'confirmed' => scheme.tertiaryContainer,
      _ => scheme.surfaceContainerHighest,
    };
    final foreground = switch (status) {
      'open' || 'proposed' => scheme.onPrimaryContainer,
      'settled' || 'confirmed' => scheme.onTertiaryContainer,
      _ => scheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _labels[status] ?? status,
        style: theme.textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _MemoErrorBanner extends StatelessWidget {
  const _MemoErrorBanner({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '加载备忘失败：$error',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
