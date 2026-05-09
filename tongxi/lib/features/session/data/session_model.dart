enum SessionStatus { scheduled, live, ended, cancelled }
enum SessionType { external, native }
enum SessionRecurrence { none, daily, weekdays, weekly, biweekly, monthly }

extension SessionRecurrenceLabel on SessionRecurrence {
  String get chineseLabel => switch (this) {
        SessionRecurrence.none => '单次',
        SessionRecurrence.daily => '每天',
        SessionRecurrence.weekdays => '工作日',
        SessionRecurrence.weekly => '每周',
        SessionRecurrence.biweekly => '双周',
        SessionRecurrence.monthly => '每月',
      };
}

class Session {
  const Session({
    required this.id,
    required this.hostId,
    required this.bookTitle,
    required this.bookCoverUrl,
    required this.topic,
    required this.description,
    required this.startAt,
    required this.durationMin,
    required this.externalUrl,
    required this.category,
    required this.status,
    required this.type,
    required this.recurrence,
    required this.recurrenceEnd,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Session.fromMap(Map<String, dynamic> m) => Session(
        id: m['id'] as String,
        hostId: m['host_id'] as String,
        bookTitle: m['book_title'] as String,
        bookCoverUrl: m['book_cover_url'] as String?,
        topic: m['topic'] as String,
        description: m['description'] as String?,
        startAt: DateTime.parse(m['start_at'] as String),
        durationMin: (m['duration_min'] as num).toInt(),
        externalUrl: m['external_url'] as String?,
        category: m['category'] as String,
        status: SessionStatus.values.byName(m['status'] as String),
        type: SessionType.values.byName(m['session_type'] as String),
        recurrence: SessionRecurrence.values
            .byName((m['recurrence'] as String?) ?? 'none'),
        recurrenceEnd: m['recurrence_end'] == null
            ? null
            : DateTime.parse(m['recurrence_end'] as String),
        createdAt: DateTime.parse(m['created_at'] as String),
        updatedAt: DateTime.parse(m['updated_at'] as String),
      );

  final String id;
  final String hostId;
  final String bookTitle;
  final String? bookCoverUrl;
  final String topic;
  final String? description;
  final DateTime startAt;
  final int durationMin;
  final String? externalUrl;
  final String category;
  final SessionStatus status;
  final SessionType type;
  final SessionRecurrence recurrence;
  final DateTime? recurrenceEnd;
  final DateTime createdAt;
  final DateTime updatedAt;

  DateTime get endAt => startAt.add(Duration(minutes: durationMin));

  Map<String, dynamic> toMap() => {
        'id': id,
        'host_id': hostId,
        'book_title': bookTitle,
        'book_cover_url': bookCoverUrl,
        'topic': topic,
        'description': description,
        'start_at': startAt.toIso8601String(),
        'duration_min': durationMin,
        'external_url': externalUrl,
        'category': category,
        'status': status.name,
        'session_type': type.name,
        'recurrence': recurrence.name,
        'recurrence_end': recurrenceEnd?.toIso8601String().substring(0, 10),
      };

  Session copyWith({
    String? bookTitle,
    String? bookCoverUrl,
    String? topic,
    String? description,
    DateTime? startAt,
    int? durationMin,
    String? externalUrl,
    String? category,
    SessionStatus? status,
    SessionType? type,
    SessionRecurrence? recurrence,
    DateTime? recurrenceEnd,
  }) =>
      Session(
        id: id,
        hostId: hostId,
        bookTitle: bookTitle ?? this.bookTitle,
        bookCoverUrl: bookCoverUrl ?? this.bookCoverUrl,
        topic: topic ?? this.topic,
        description: description ?? this.description,
        startAt: startAt ?? this.startAt,
        durationMin: durationMin ?? this.durationMin,
        externalUrl: externalUrl ?? this.externalUrl,
        category: category ?? this.category,
        status: status ?? this.status,
        type: type ?? this.type,
        recurrence: recurrence ?? this.recurrence,
        recurrenceEnd: recurrenceEnd ?? this.recurrenceEnd,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
      );
}
