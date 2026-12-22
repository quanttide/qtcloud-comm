class Message {
  const Message({
    required this.id,
    required this.content,
    required this.type,
    required this.createdAt,
    this.sender = '',
    this.recipients = const [],
    this.updatedAt,
  });

  final String id;
  final String content;
  final String type;
  final String sender;
  final List<String> recipients;
  final String createdAt;
  final String? updatedAt;

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String? ?? '',
      content: json['content'] as String? ?? '',
      type: json['type'] as String? ?? '',
      sender: json['sender'] as String? ?? '',
      recipients: _decodeStrings(json['recipients']),
      createdAt: json['created_at'] as String? ?? '',
      updatedAt: json['updated_at'] as String?,
    );
  }
}

List<String> _decodeStrings(Object? value) {
  if (value is! List<dynamic>) {
    return const [];
  }
  return value.whereType<String>().toList(growable: false);
}
