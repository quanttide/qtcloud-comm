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
                            onCreate: _createMemo,
                            onEdit: _editMemo,
                            onAppendMessages: _appendMessages,
                            onSettle: _settleMemo,
                            onArchive: _archiveMemo,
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
          FilledButton.icon(
            onPressed: _createMemo,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('新建备忘'),
          ),
          const SizedBox(width: 12),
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

  Future<void> _createMemo() async {
    final draft = await showDialog<_MemoDraft>(
      context: context,
      builder: (context) => const _MemoFormDialog(),
    );
    if (draft == null) {
      return;
    }
    await _runWrite(
      () => _apiClient.createMemo(
        title: draft.title,
        body: draft.body,
        participants: draft.participants,
        sourceMessageIds: draft.sourceMessageIds,
      ),
    );
  }

  Future<void> _editMemo(Memo memo) async {
    final draft = await showDialog<_MemoDraft>(
      context: context,
      builder: (context) => _MemoFormDialog(initial: memo),
    );
    if (draft == null) {
      return;
    }
    await _runWrite(
      () => _apiClient.updateMemo(
        id: memo.id,
        title: draft.title,
        body: draft.body,
      ),
    );
  }

  Future<void> _appendMessages(Memo memo) async {
    final ids = await showDialog<List<String>>(
      context: context,
      builder: (context) => const _AppendMessagesDialog(),
    );
    if (ids == null || ids.isEmpty) {
      return;
    }
    await _runWrite(
      () => _apiClient.appendMemoMessages(id: memo.id, messageIds: ids),
    );
  }

  Future<void> _settleMemo(Memo memo) async {
    final draft = await showDialog<_SettleDraft>(
      context: context,
      builder: (context) => _SettleDialog(memo: memo),
    );
    if (draft == null) {
      return;
    }
    await _runWrite(
      () => _apiClient.settleMemo(
        id: memo.id,
        settledBy: draft.settledBy,
        conclusionTitle: draft.conclusionTitle,
        conclusionDescription: draft.conclusionDescription,
        participants: draft.participants,
        body: draft.body,
      ),
    );
  }

  Future<void> _archiveMemo(Memo memo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('归档备忘'),
        content: Text('归档“${memo.title}”后全部字段只读，血缘链锁定。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('归档'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _runWrite(() => _apiClient.archiveMemo(id: memo.id));
  }

  Future<void> _runWrite(Future<Memo> Function() action) async {
    try {
      final memo = await action();
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedId = memo.id;
        _startLoad();
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('保存失败：$error')));
    }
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
  const _MemoDetail({
    required this.memo,
    required this.lineageFuture,
    required this.onCreate,
    required this.onEdit,
    required this.onAppendMessages,
    required this.onSettle,
    required this.onArchive,
  });

  final Memo? memo;
  final Future<MemoLineage>? lineageFuture;
  final VoidCallback onCreate;
  final void Function(Memo) onEdit;
  final void Function(Memo) onAppendMessages;
  final void Function(Memo) onSettle;
  final void Function(Memo) onArchive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final memo = this.memo;
    if (memo == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '在左侧选择一条备忘查看收口详情。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('新建备忘'),
            ),
          ],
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (memo.status == 'open') ...[
                OutlinedButton.icon(
                  onPressed: () => onEdit(memo),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('编辑'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onAppendMessages(memo),
                  icon: const Icon(Icons.playlist_add, size: 18),
                  label: const Text('追加来源'),
                ),
                FilledButton.icon(
                  onPressed: () => onSettle(memo),
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('标记共识'),
                ),
              ] else if (memo.status == 'settled') ...[
                OutlinedButton.icon(
                  onPressed: () => onArchive(memo),
                  icon: const Icon(Icons.archive_outlined, size: 18),
                  label: const Text('归档'),
                ),
              ] else
                Text(
                  '已归档，全部字段只读。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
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

class _MemoDraft {
  const _MemoDraft({
    required this.title,
    required this.body,
    this.participants = const [],
    this.sourceMessageIds = const [],
  });

  final String title;
  final String body;
  final List<String> participants;
  final List<String> sourceMessageIds;
}

class _SettleDraft {
  const _SettleDraft({
    required this.conclusionTitle,
    required this.conclusionDescription,
    required this.settledBy,
    required this.participants,
    required this.body,
  });

  final String conclusionTitle;
  final String conclusionDescription;
  final String settledBy;
  final List<String> participants;
  final String body;
}

List<String> _splitIds(String raw) {
  return raw
      .split(RegExp(r'[,，\s]+'))
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList(growable: false);
}

class _MemoFormDialog extends StatefulWidget {
  const _MemoFormDialog({this.initial});

  final Memo? initial;

  @override
  State<_MemoFormDialog> createState() => _MemoFormDialogState();
}

class _MemoFormDialogState extends State<_MemoFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  late final TextEditingController _participantsController;
  late final TextEditingController _messagesController;

  bool get _isCreate => widget.initial == null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _bodyController = TextEditingController(text: initial?.body ?? '');
    _participantsController = TextEditingController(
      text: (initial?.participants ?? const []).join(', '),
    );
    _messagesController = TextEditingController(
      text: (initial?.sourceMessageIds ?? const []).join(', '),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _participantsController.dispose();
    _messagesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isCreate ? '新建备忘' : '编辑备忘'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _titleController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '主题',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? '请输入主题' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bodyController,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: '结论正文',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_isCreate) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _participantsController,
                    decoration: const InputDecoration(
                      labelText: '参与人',
                      helperText: '多个参与人用逗号分隔',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _messagesController,
                    decoration: const InputDecoration(
                      labelText: '来源消息',
                      helperText: '多个消息 ID 用逗号分隔，来源只追加',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) {
              return;
            }
            Navigator.pop(
              context,
              _MemoDraft(
                title: _titleController.text.trim(),
                body: _bodyController.text.trim(),
                participants: _isCreate
                    ? _splitIds(_participantsController.text)
                    : const [],
                sourceMessageIds: _isCreate
                    ? _splitIds(_messagesController.text)
                    : const [],
              ),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _AppendMessagesDialog extends StatefulWidget {
  const _AppendMessagesDialog();

  @override
  State<_AppendMessagesDialog> createState() => _AppendMessagesDialogState();
}

class _AppendMessagesDialogState extends State<_AppendMessagesDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('追加来源消息'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 520,
          child: TextFormField(
            controller: _controller,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: '消息 ID',
              helperText: '多个用逗号分隔；来源只追加，不可删改',
              border: OutlineInputBorder(),
            ),
            validator: (value) => value == null || _splitIds(value).isEmpty
                ? '请输入消息 ID'
                : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) {
              return;
            }
            Navigator.pop(context, _splitIds(_controller.text));
          },
          child: const Text('追加'),
        ),
      ],
    );
  }
}

class _SettleDialog extends StatefulWidget {
  const _SettleDialog({required this.memo});

  final Memo memo;

  @override
  State<_SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends State<_SettleDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _settledByController;
  late final TextEditingController _participantsController;
  late final TextEditingController _bodyController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.memo.title);
    _descriptionController = TextEditingController();
    _settledByController = TextEditingController();
    _participantsController = TextEditingController(
      text: widget.memo.participants.join(', '),
    );
    _bodyController = TextEditingController(text: widget.memo.body);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _settledByController.dispose();
    _participantsController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('标记共识'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _titleController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '结论标题',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? '请输入结论标题' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '结论描述',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _settledByController,
                  decoration: const InputDecoration(
                    labelText: '拍板人',
                    helperText: '必填；标记共识只能由人触发',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? '请输入拍板人' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _participantsController,
                  decoration: const InputDecoration(
                    labelText: '参与人',
                    helperText: '收口后冻结，多个用逗号分隔',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bodyController,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: '结论正文',
                    helperText: '留空时由结论生成',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) {
              return;
            }
            Navigator.pop(
              context,
              _SettleDraft(
                conclusionTitle: _titleController.text.trim(),
                conclusionDescription: _descriptionController.text.trim(),
                settledBy: _settledByController.text.trim(),
                participants: _splitIds(_participantsController.text),
                body: _bodyController.text.trim(),
              ),
            );
          },
          child: const Text('收口'),
        ),
      ],
    );
  }
}
