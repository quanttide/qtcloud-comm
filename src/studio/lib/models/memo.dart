import 'consensus.dart';

class Message {
  const Message({
    required this.id,
    required this.content,
    required this.type,
    required this.createdAt,
  });

  final String id;
  final String content;
  final String type;
  final String createdAt;

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String? ?? '',
      content: json['content'] as String? ?? '',
      type: json['type'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class Memo {
  const Memo({
    required this.id,
    required this.title,
    this.body = '',
    this.status = 'open',
    this.consensusId,
    this.participants = const [],
    this.sourceMessageIds = const [],
    this.settledAt,
    this.settledBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final String status;
  final String? consensusId;
  final List<String> participants;
  final List<String> sourceMessageIds;
  final String? settledAt;
  final String? settledBy;
  final String createdAt;
  final String updatedAt;

  factory Memo.fromJson(Map<String, dynamic> json) {
    return Memo(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      status: json['status'] as String? ?? 'open',
      consensusId: json['consensus_id'] as String?,
      participants: _decodeStrings(json['participants']),
      sourceMessageIds: _decodeStrings(json['source_message_ids']),
      settledAt: json['settled_at'] as String?,
      settledBy: json['settled_by'] as String?,
      createdAt: json['created_at'] as String? ?? '',
      updatedAt: json['updated_at'] as String? ?? '',
    );
  }
}

class MemoLineage {
  const MemoLineage({
    required this.memoId,
    this.sourceMessages = const [],
    this.consensus,
    this.settledAt,
    this.settledBy,
  });

  final String memoId;
  final List<Message> sourceMessages;
  final Consensus? consensus;
  final String? settledAt;
  final String? settledBy;

  factory MemoLineage.fromJson(Map<String, dynamic> json) {
    final consensus = json['consensus'];
    return MemoLineage(
      memoId: json['memo_id'] as String? ?? '',
      sourceMessages: switch (json['source_messages']) {
        final List<dynamic> values =>
          values
              .whereType<Map<String, dynamic>>()
              .map(Message.fromJson)
              .toList(growable: false),
        _ => const <Message>[],
      },
      consensus: consensus is Map<String, dynamic>
          ? Consensus.fromJson(consensus)
          : null,
      settledAt: json['settled_at'] as String?,
      settledBy: json['settled_by'] as String?,
    );
  }
}

List<String> _decodeStrings(Object? value) {
  if (value is! List<dynamic>) {
    return const [];
  }
  return value.whereType<String>().toList(growable: false);
}
