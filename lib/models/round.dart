import 'dart:math' as math;

class RoundEntry {
  RoundEntry({
    required this.playerId,
    required this.delta,
  });

  final String playerId;
  final int delta;

  Map<String, dynamic> toJson() {
    return {
      'playerId': playerId,
      'delta': delta,
    };
  }

  static RoundEntry fromJson(Map<String, dynamic> json) {
    return RoundEntry(
      playerId: json['playerId'] as String,
      delta: json['delta'] as int,
    );
  }
}

class RoundModel {
  RoundModel({
    required this.index,
    required this.entries,
    required this.createdAt,
    this.changedAt,
  });

  final int index;
  final List<RoundEntry> entries;
  final DateTime createdAt;

  /// When a score in this round last changed. Null when none did, in races, and
  /// in rounds saved before this was kept.
  final DateTime? changedAt;

  Map<String, dynamic> toJson() {
    return {
      'index': index,
      'entries': entries.map((e) => e.toJson()).toList(growable: false),
      'createdAt': createdAt.toIso8601String(),
      if (changedAt != null) 'changedAt': changedAt!.toIso8601String(),
    };
  }

  /// [unknownTime] is for rounds saved before their time was kept.
  static RoundModel fromJson(
    Map<String, dynamic> json, {
    required DateTime unknownTime,
  }) {
    return RoundModel(
      index: json['index'] as int,
      entries: (json['entries'] as List<dynamic>)
          .map((e) => RoundEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : unknownTime,
      changedAt: json['changedAt'] != null
          ? DateTime.parse(json['changedAt'] as String)
          : null,
    );
  }

  int totalForPlayer(String playerId) {
    return entries
        .where((e) => e.playerId == playerId)
        .fold(0, (sum, e) => sum + e.delta);
  }

  int get roundTotal =>
      entries.fold<int>(0, (sum, e) => sum + e.delta);

  /// Who gained the most this round. Several when tied, none when nobody
  /// gained.
  Set<String> get topScorerIds {
    final best = entries.fold(0, (max, e) => math.max(max, e.delta));
    return {
      if (best > 0)
        for (final e in entries)
          if (e.delta == best) e.playerId,
    };
  }
}

