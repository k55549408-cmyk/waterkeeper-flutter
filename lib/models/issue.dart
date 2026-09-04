class IssueReply {
  final String from; // 'admin' or 'user'
  final String text;
  final int at;
  IssueReply({required this.from, required this.text, required this.at});

  factory IssueReply.fromMap(Map<String, dynamic> map) => IssueReply(
        from: map['from'] ?? 'admin',
        text: map['text'] ?? '',
        at: map['at'] ?? 0,
      );

  Map<String, dynamic> toMap() => {'from': from, 'text': text, 'at': at};
}

class Issue {
  final String id;
  final String deviceId;
  final String name;
  final String text;
  final int createdAt;
  bool read;
  final List<IssueReply> replies;

  Issue({
    required this.id,
    required this.deviceId,
    required this.name,
    required this.text,
    required this.createdAt,
    this.read = false,
    this.replies = const [],
  });

  factory Issue.fromMap(String id, Map<String, dynamic> map) => Issue(
        id: id,
        deviceId: map['deviceId'] ?? '',
        name: map['name'] ?? '',
        text: map['text'] ?? '',
        createdAt: map['createdAt'] ?? 0,
        read: map['read'] ?? false,
        replies: ((map['replies'] as List?) ?? [])
            .map((r) => IssueReply.fromMap(Map<String, dynamic>.from(r)))
            .toList(),
      );

  Map<String, dynamic> toMap() => {
        'deviceId': deviceId,
        'name': name,
        'text': text,
        'createdAt': createdAt,
        'read': read,
        'replies': replies.map((r) => r.toMap()).toList(),
      };
}
