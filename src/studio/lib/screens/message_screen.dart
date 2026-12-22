import 'package:flutter/material.dart';

import '../models/message.dart';
import '../services/consensus_api.dart';

typedef MessageLoader = Future<List<Message>> Function();
typedef MessageDetailLoader = Future<Message> Function(String messageId);
typedef MessageSender =
    Future<Message> Function({
      required String content,
      required List<String> recipients,
    });

/// 消息页面：查看自己参与的消息，并给其他成员发消息。
class MessageScreen extends StatefulWidget {
  const MessageScreen({
    super.key,
    this.loadMessages,
    this.loadMessage,
    this.sendMessage,
    this.apiClient,
  });

  final MessageLoader? loadMessages;
  final MessageDetailLoader? loadMessage;
  final MessageSender? sendMessage;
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
                  '沟通的原始记录：发消息给其他成员，谁在什么时间说了什么。',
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
            onPressed: _composeMessage,
            icon: const Icon(Icons.send_outlined, size: 18),
            label: const Text('发消息'),
          ),
          const SizedBox(width: 12),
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

  Future<void> _composeMessage() async {
    final draft = await showDialog<_MessageDraft>(
      context: context,
      builder: (context) => const _MessageFormDialog(),
    );
    if (draft == null) {
      return;
    }

    try {
      final sent = await _sendMessage(draft);
      if (!mounted) {
        return;
      }
      final future = _loadMessages();
      setState(() {
        _messagesFuture = future;
        _selectedId = sent.id;
        _detailFuture = Future.value(sent);
      });
      _syncSelection(future);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('发送失败：$error')));
    }
  }

  Future<Message> _sendMessage(_MessageDraft draft) {
    final sender = widget.sendMessage;
    if (sender != null) {
      return sender(content: draft.content, recipients: draft.recipients);
    }
    return _apiClient.createMessage(
      content: draft.content,
      recipients: draft.recipients,
    );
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
                    '还没有消息，发一条消息或等其他成员发来消息。',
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
                        _messageAudience(message),
                        maxLines: 2,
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
              if (detail.sender.isNotEmpty)
                _DetailRow(label: '发送人', value: detail.sender),
              if (detail.recipients.isNotEmpty)
                _DetailRow(label: '收件人', value: detail.recipients.join('、')),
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

class _MessageDraft {
  const _MessageDraft({required this.content, required this.recipients});

  final String content;
  final List<String> recipients;
}

class _MessageFormDialog extends StatefulWidget {
  const _MessageFormDialog();

  @override
  State<_MessageFormDialog> createState() => _MessageFormDialogState();
}

class _MessageFormDialogState extends State<_MessageFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _recipients = TextEditingController();
  final _content = TextEditingController();

  @override
  void dispose() {
    _recipients.dispose();
    _content.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final recipients = _parseRecipients(_recipients.text);
    Navigator.of(
      context,
    ).pop(_MessageDraft(content: _content.text.trim(), recipients: recipients));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('发消息'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _recipients,
                decoration: const InputDecoration(
                  labelText: '收件人',
                  helperText: '多个用户名用逗号或空格分隔',
                ),
                validator: (value) =>
                    _parseRecipients(value ?? '').isEmpty ? '收件人不能为空' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _content,
                decoration: const InputDecoration(
                  labelText: '正文',
                  alignLabelWithHint: true,
                ),
                minLines: 4,
                maxLines: 8,
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? '正文不能为空' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('发送')),
      ],
    );
  }
}

List<String> _parseRecipients(String value) {
  final recipients = <String>[];
  final seen = <String>{};
  for (final part in value.split(RegExp(r'[,，;；\s]+'))) {
    final recipient = part.trim();
    if (recipient.isEmpty) {
      continue;
    }
    final key = recipient.toLowerCase();
    if (!seen.add(key)) {
      continue;
    }
    recipients.add(recipient);
  }
  return recipients;
}

String _messageAudience(Message message) {
  final sender = message.sender.isEmpty ? '未记录' : message.sender;
  final recipients = message.recipients.isEmpty
      ? '未记录'
      : message.recipients.join('、');
  return '${messageTypeLabel(message.type)} · $sender → $recipients\n'
      '${message.createdAt}';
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
