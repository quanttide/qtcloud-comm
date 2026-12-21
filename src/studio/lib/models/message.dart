class Message {
  const Message({
    required this.id,
    required this.content,
    required this.type,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String content;
  final String type;
  final String createdAt;
  final String? updatedAt;

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String? ?? '',
      content: json['content'] as String? ?? '',
      type: json['type'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      updatedAt: json['updated_at'] as String?,
    );
  }
}
