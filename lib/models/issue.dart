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

class KbEntry {
  final String id;
  final String question;
  final String answer;
  final String? sourceIssueId;
  final int createdAt;
  final String? adminHash;

  KbEntry({
    required this.id,
    required this.question,
    required this.answer,
    this.sourceIssueId,
    required this.createdAt,
    this.adminHash,
  });

  factory KbEntry.fromMap(String id, Map<String, dynamic> map) => KbEntry(
        id: id,
        question: map['question'] ?? '',
        answer: map['answer'] ?? '',
        sourceIssueId: map['sourceIssueId'],
        createdAt: map['createdAt'] ?? 0,
        adminHash: map['adminHash'],
      );

  Map<String, dynamic> toMap() => {
        'question': question,
        'answer': answer,
        'sourceIssueId': sourceIssueId,
        'createdAt': createdAt,
        if (adminHash != null) 'adminHash': adminHash,
      };
}

class UnansweredQuestion {
  final String id;
  final String question;
  final String deviceId;
  final int createdAt;

  UnansweredQuestion({
    required this.id,
    required this.question,
    required this.deviceId,
    required this.createdAt,
  });

  factory UnansweredQuestion.fromMap(String id, Map<String, dynamic> map) =>
      UnansweredQuestion(
        id: id,
        question: map['question'] ?? '',
        deviceId: map['deviceId'] ?? '',
        createdAt: map['createdAt'] ?? 0,
      );

  Map<String, dynamic> toMap() => {
        'question': question,
        'deviceId': deviceId,
        'createdAt': createdAt,
      };
}
