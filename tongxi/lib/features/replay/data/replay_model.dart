enum ReplayType {
  video,
  audio,
  text;

  String toDb() => name;

  static ReplayType fromDb(String v) {
    switch (v) {
      case 'video':
        return ReplayType.video;
      case 'audio':
        return ReplayType.audio;
      case 'text':
        return ReplayType.text;
      default:
        throw ArgumentError('Unknown replay type: $v');
    }
  }
}

class Replay {
  const Replay({
    required this.id,
    required this.sessionId,
    required this.type,
    required this.urlOrContent,
    required this.createdAt,
  });

  final String id;
  final String sessionId;
  final ReplayType type;
  final String urlOrContent;
  final DateTime createdAt;

  factory Replay.fromMap(Map<String, dynamic> m) => Replay(
        id: m['id'] as String,
        sessionId: m['session_id'] as String,
        type: ReplayType.fromDb(m['type'] as String),
        urlOrContent: m['url_or_content'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'session_id': sessionId,
        'type': type.toDb(),
        'url_or_content': urlOrContent,
        'created_at': createdAt.toIso8601String(),
      };
}
