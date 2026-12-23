import 'package:material_ui/material_ui.dart';

import 'play_session.dart';

class Player {
  Player({
    required this.id,
    required this.name,
    required this.color,
    this.sessions = const [],
  });

  final String id;
  final String name;
  final Color color;

  /// Times at the table, oldest first. Empty in race mode, which does not
  /// track check in and check out.
  final List<PlaySession> sessions;

  bool get isCheckedOut => sessions.isNotEmpty && !sessions.last.isOpen;

  Player checkedIn(DateTime time) {
    if (sessions.isNotEmpty && sessions.last.isOpen) return this;
    return copyWith(sessions: [...sessions, PlaySession(checkIn: time)]);
  }

  Player checkedOut(DateTime time) {
    if (sessions.isEmpty || !sessions.last.isOpen) return this;
    return copyWith(
      sessions: [
        ...sessions.take(sessions.length - 1),
        sessions.last.closedAt(time),
      ],
    );
  }

  /// Away from the table since [time]: nothing after it counts.
  Player leftBy(DateTime time) => copyWith(
    sessions: [
      for (final s in sessions)
        s.checkOut?.isAfter(time) ?? true ? s.closedAt(time) : s,
    ],
  );

  Player copyWith({
    String? id,
    String? name,
    Color? color,
    List<PlaySession>? sessions,
  }) {
    return Player(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      sessions: sessions ?? this.sessions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'color': color.toARGB32(),
      if (sessions.isNotEmpty)
        'sessions': sessions.map((s) => s.toJson()).toList(growable: false),
    };
  }

  static Player fromJson(Map<String, dynamic> json) {
    return Player(
      id: json['id'] as String,
      name: json['name'] as String,
      color: Color(json['color'] as int),
      sessions: [
        for (final s in json['sessions'] as List<dynamic>? ?? const [])
          PlaySession.fromJson(s as Map<String, dynamic>),
      ],
    );
  }
}

