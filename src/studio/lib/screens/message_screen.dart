import 'package:flutter/material.dart';

import '../models/message.dart';
import '../services/consensus_api.dart';

typedef MessageLoader = Future<List<Message>> Function();
typedef MessageDetailLoader = Future<Message> Function(String messageId);

/// 消息页面：展示 Provider 里的原始消息，只读。
class MessageScreen extends StatefulWidget {
  const MessageScreen({
    super.key,
    this.loadMessages,
    this.loadMessage,
    this.apiClient,
  });

  final MessageLoader? loadMessages;
  final MessageDetailLoader? loadMessage;
  final ConsensusApiClient? apiClient;

  @override
  State<MessageScreen> createState() => _MessageScreenState();
}

class _MessageScreenState extends State<MessageScreen> {
  late final ConsensusApiClient _apiClient;
  Future<List<Message>>? _messagesFuture;
  Future<Message>? _detailFuture;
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
            child: FutureBuilder<List<Message>>(
              future: _messagesFuture,
              builder: (context, snapshot) {
                final messages = snapshot.data ?? const <Message>[];
                final isLoading =
                    snapshot.connectionState == ConnectionState.waiting;
                final error = snapshot.error;
                final selected = messages
                    .where((message) => message.id == _selectedId)
                    .firstOrNull;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (error != null)
                      _MessageErrorBanner(
                        error: error,
                        onRetry: () => setState(_startLoad),
                      ),
                    if (isLoading) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final list = _MessageList(
                            messages: messages,
                            selectedId: _selectedId,
                            onSelect: _select,
                            onRefresh: () => setState(_startLoad),
                          );
                          final detail = _MessageDetail(
                            message: selected,
                            detailFuture: selected == null
                                ? null
                                : _detailFuture,
                          );
                          if (constraints.maxWidth < 900) {
                            return ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                SizedBox(height: 420, child: list),
                                const SizedBox(height: 16),
                                SizedBox(height: 460, child: detail),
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
                  '消息',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '沟通的原始记录：谁在什么时间说了什么。正文写入后不可修改。',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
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

  void _startLoad() {
    final future = _loadMessages();
    _messagesFuture = future;
    _detailFuture = null;
    _syncSelection(future);
  }

  Future<List<Message>> _loadMessages() {
    final loader = widget.loadMessages;
    if (loader != null) {
      return loader();
    }
    return _apiClient.listMessages();
  }

  Future<Message> _loadMessage(String messageId) {
    final loader = widget.loadMessage;
    if (loader != null) {
      return loader(messageId);
    }
    return _apiClient.getMessage(messageId);
  }

  Future<void> _syncSelection(Future<List<Message>> future) async {
    try {
      final messages = await future;
      if (!mounted || !identical(future, _messagesFuture)) {
        return;
      }
      setState(() {
        final stillSelected = messages
            .where((message) => message.id == _selectedId)
            .firstOrNull;
        if (stillSelected == null) {
          _selectedId = messages.isEmpty ? null : messages.first.id;
        }
        _detailFuture = _selectedId == null ? null : _loadMessage(_selectedId!);
      });
    } catch (_) {
      // 列表加载失败由 FutureBuilder 展示，这里只保持当前选中态。
    }
  }

  void _select(String messageId) {
    if (messageId == _selectedId && _detailFuture != null) {
      return;
    }
    setState(() {
      _selectedId = messageId;
      _detailFuture = _loadMessage(messageId);
    });
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.messages,
    required this.selectedId,
    required this.onSelect,
    required this.onRefresh,
  });

  final List<Message> messages;
  final String? selectedId;
  final void Function(String messageId) onSelect;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            '${messages.length} 条消息',
            style: theme.textTheme.titleSmall,
          ),
        ),
        Expanded(
          child: messages.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '还没有消息，消息由适配层摄取后出现在这里。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: messages.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    return ListTile(
                      selected: message.id == selectedId,
                      leading: Icon(_typeIcon(message.type)),
                      title: Text(
                        message.content.isEmpty ? '（空消息）' : message.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${messageTypeLabel(message.type)} · '
                        '${message.createdAt}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => onSelect(message.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MessageDetail extends StatelessWidget {
  const _MessageDetail({required this.message, required this.detailFuture});

  final Message? message;
  final Future<Message>? detailFuture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = this.message;
    if (message == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        child: Text(
          '在左侧选择一条消息查看详情。',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final future = detailFuture;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: FutureBuilder<Message>(
        future: future,
        builder: (context, snapshot) {
          final detail = snapshot.data ?? message;
          final isLoading = snapshot.connectionState == ConnectionState.waiting;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '消息详情',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Chip(
                    avatar: Icon(_typeIcon(detail.type), size: 18),
                    label: Text(messageTypeLabel(detail.type)),
                  ),
                ],
              ),
              if (isLoading) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(minHeight: 2),
              ],
              if (snapshot.hasError) ...[
                const SizedBox(height: 12),
                Text(
                  '消息详情加载失败：${snapshot.error}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _DetailRow(label: '消息 ID', value: detail.id),
              _DetailRow(label: '创建时间', value: detail.createdAt),
              if (detail.updatedAt != null && detail.updatedAt!.isNotEmpty)
                _DetailRow(label: '更新时间', value: detail.updatedAt!),
              const SizedBox(height: 16),
              Text('正文', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                detail.content.isEmpty ? '消息正文为空。' : detail.content,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          );
        },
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
            width: 92,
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

class _MessageErrorBanner extends StatelessWidget {
  const _MessageErrorBanner({required this.error, required this.onRetry});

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
              '加载消息失败：$error',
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

String messageTypeLabel(String type) {
  return switch (type) {
    'user' => '用户',
    'agent' => '智能体',
    'system' => '系统',
    _ => type.isEmpty ? '未知' : type,
  };
}

IconData _typeIcon(String type) {
  return switch (type) {
    'user' => Icons.person_outline,
    'agent' => Icons.smart_toy_outlined,
    'system' => Icons.settings_outlined,
    _ => Icons.chat_bubble_outline,
  };
}
