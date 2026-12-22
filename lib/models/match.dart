import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'charge.dart';
import 'color.dart';
import 'play_session.dart';
import 'player.dart';
import 'round.dart';

/// What a point is worth unless changed, in cents.
const kDefaultPointValue = 1000;

enum GameMode {
  zeroSum,
  raceToRacks;

  String get displayName {
    switch (this) {
      case GameMode.zeroSum:
        return 'Đánh Đền';
      case GameMode.raceToRacks:
        return 'Race to Racks';
    }
  }
}

class MatchModel {
  MatchModel({
    required this.id,
    required this.createdAt,
    this.endedAt,
    required this.players,
    required this.rounds,
    this.gameMode = GameMode.zeroSum,
    this.raceTarget = 7,
    this.tableRate = 0,
    this.pointValue = kDefaultPointValue,
    this.charges = const [],
  });

  final String id;
  final DateTime createdAt;
  final DateTime? endedAt;
  final List<Player> players;
  final List<RoundModel> rounds;
  final GameMode gameMode;
  final int raceTarget;

  /// Price of the table per hour in cents, or 0 when it is not charged.
  final int tableRate;

  /// What each point is worth in cents, or 0 when not playing for money.
  final int pointValue;

  /// Items players owe besides the table, oldest first.
  final List<Charge> charges;

  /// When the match ended for certain, or null while it can still go on.
  DateTime? get effectiveEndTime {
    if (endedAt != null) return endedAt;
    if (raceWinner != null && rounds.isNotEmpty) {
      return rounds.last.createdAt;
    }
    if (!isRaceMode &&
        players.isNotEmpty &&
        players.every((p) => p.isCheckedOut)) {
      // Everyone has left the table, so the clock stops with the last one.
      return players
          .map((p) => p.sessions.last.checkOut!)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }
    return null;
  }

  /// When a score last changed or, if that was later, a player last checked in
  /// or out. Null before the first score.
  DateTime? get lastPlayedAt {
    final index = rounds.lastIndexWhere(
      (r) => r.changedAt != null || r.entries.any((e) => e.delta != 0),
    );
    if (index < 0) return null;
    final round = rounds[index];
    return [
      // Without a time of its own, a round ended when the next one was opened.
      round.changedAt ??
          (index + 1 < rounds.length ? rounds[index + 1] : round).createdAt,
      for (final p in players)
        for (final s in p.sessions) s.checkOut ?? s.checkIn,
    ].reduce((a, b) => a.isAfter(b) ? a : b);
  }

  /// Where the clock stands at [now]. Nobody has to end a Đánh Đền match for
  /// its clock to stop: it only counts up to when it was last played.
  DateTime clockAt(DateTime now) =>
      effectiveEndTime ?? (isRaceMode ? null : lastPlayedAt) ?? now;

  /// How long [player] has been at the table, breaks excluded.
  Duration playTimeFor(Player player, {DateTime? now}) =>
      _unionOf(player.sessions, clockAt(now ?? DateTime.now()));

  /// Time during which at least one of the [sessions] was running.
  static Duration _unionOf(List<PlaySession> sessions, DateTime openEnd) {
    final sorted = [...sessions]
      ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
    var total = Duration.zero;
    DateTime? coveredUntil;
    for (final session in sorted) {
      final end = session.checkOut ?? openEnd;
      final start = coveredUntil != null && coveredUntil.isAfter(session.checkIn)
          ? coveredUntil
          : session.checkIn;
      if (end.isAfter(start)) {
        total += end.difference(start);
        coveredUntil = end;
      }
    }
    return total;
  }

  /// Checks [playerId] in when they are out, and out when they are in.
  MatchModel togglePresence(String playerId, DateTime now) {
    return copyWith(
      players: [
        for (final p in players)
          if (p.id != playerId)
            p
          else if (p.isCheckedOut)
            p.checkedIn(now)
          else
            p.checkedOut(now),
      ],
    );
  }

  /// Stops the clock at [now], or when the last player left if that was before.
  MatchModel ended(DateTime now) => endedAt != null
      ? this
      : copyWith(endedAt: effectiveEndTime ?? now);

  /// Ends a match that nobody ended, at the time it was last played.
  MatchModel autoEnded(DateTime now) => ended(lastPlayedAt ?? now);

  /// Reopens an ended match, so play can continue from [now].
  ///
  /// The time since it ended is a break for everyone still checked in, unless
  /// [countGap] says they were playing all along.
  MatchModel resumed(DateTime now, {bool countGap = false}) {
    final end = endedAt;
    if (end == null || isRaceMode) return this;
    if (countGap) return copyWith(clearEndedAt: true);
    return copyWith(
      clearEndedAt: true,
      players: [
        for (final p in players)
          p.isCheckedOut ? p : p.checkedOut(end).checkedIn(now),
      ],
    );
  }

  Duration get duration => durationAt(DateTime.now());

  /// Length of the match up to [clockAt] the time [now].
  Duration durationAt(DateTime now) {
    if (!isRaceMode) {
      return _unionOf(
        [for (final p in players) ...p.sessions],
        clockAt(now),
      );
    }
    final d = clockAt(now).difference(createdAt);
    return d.isNegative ? Duration.zero : d;
  }

  String get formattedDuration {
    final d = duration;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      final hours = d.inHours.toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  bool get isRaceMode => gameMode == GameMode.raceToRacks;

  Player? get raceWinner {
    if (!isRaceMode) return null;
    for (final player in players) {
      if (scoreFor(player.id) >= raceTarget) {
        return player;
      }
    }
    return null;
  }

  static String _nameAt(List<String> names, int index) =>
      index < names.length ? names[index] : 'Player ${index + 1}';

  /// Starts with everyone in [names], topped up to two players.
  factory MatchModel.createDefault({
    List<String> names = const [],
    int tableRate = 0,
    int pointValue = kDefaultPointValue,
  }) {
    final now = DateTime.now();
    return MatchModel(
      id: now.microsecondsSinceEpoch.toString(),
      createdAt: now,
      gameMode: GameMode.zeroSum,
      tableRate: tableRate,
      pointValue: pointValue,
      players: [
        for (var i = 0; i < math.max(2, names.length); i++)
          Player(
            id: 'p${i + 1}',
            name: _nameAt(names, i),
            color: kPlayerColors[i % kPlayerColors.length],
            sessions: [PlaySession(checkIn: now)],
          ),
      ],
      rounds: [],
    );
  }

  /// A race is between two players, so only the first two [names] are used.
  factory MatchModel.createRaceDefault({
    List<String> names = const [],
    int raceTarget = 7,
  }) {
    final now = DateTime.now();
    return MatchModel(
      id: now.microsecondsSinceEpoch.toString(),
      createdAt: now,
      gameMode: GameMode.raceToRacks,
      raceTarget: raceTarget,
      players: [
        Player(
          id: 'p1',
          name: _nameAt(names, 0),
          color: const Color(0xFF00E5FF),
        ),
        Player(
          id: 'p2',
          name: _nameAt(names, 1),
          color: const Color(0xFFFF4081),
        ),
      ],
      rounds: [],
    );
  }

  MatchModel copyWith({
    String? id,
    DateTime? createdAt,
    DateTime? endedAt,
    bool clearEndedAt = false,
    List<Player>? players,
    List<RoundModel>? rounds,
    GameMode? gameMode,
    int? raceTarget,
    int? tableRate,
    int? pointValue,
    List<Charge>? charges,
  }) {
    return MatchModel(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      endedAt: clearEndedAt ? null : (endedAt ?? this.endedAt),
      players: players ?? this.players,
      rounds: rounds ?? this.rounds,
      gameMode: gameMode ?? this.gameMode,
      raceTarget: raceTarget ?? this.raceTarget,
      tableRate: tableRate ?? this.tableRate,
      pointValue: pointValue ?? this.pointValue,
      charges: charges ?? this.charges,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'createdAt': createdAt.toIso8601String(),
      if (endedAt != null) 'endedAt': endedAt!.toIso8601String(),
      'players': players.map((p) => p.toJson()).toList(growable: false),
      'rounds': rounds.map((r) => r.toJson()).toList(growable: false),
      'gameMode': gameMode.name,
      'raceTarget': raceTarget,
      if (tableRate > 0) 'tableRateCents': tableRate,
      'pointValueCents': pointValue,
      if (charges.isNotEmpty)
        'chargesInCents': charges.map((c) => c.toJson()).toList(growable: false),
    };
  }

  static MatchModel fromJson(Map<String, dynamic> json) {
    final modeName = json['gameMode'] as String?;
    final gameMode = GameMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => GameMode.zeroSum,
    );
    final raceTarget = (json['raceTarget'] as num?)?.toInt() ?? 7;
    final endedAtStr = json['endedAt'] as String?;
    final endedAt = endedAtStr != null ? DateTime.parse(endedAtStr) : null;

    final createdAt = DateTime.parse(json['createdAt'] as String);

    return MatchModel(
      id: json['id'] as String,
      createdAt: createdAt,
      endedAt: endedAt,
      players: (json['players'] as List<dynamic>)
          .map((e) => Player.fromJson(e as Map<String, dynamic>))
          .map(
            (p) => gameMode == GameMode.zeroSum && p.sessions.isEmpty
                ? p.checkedIn(_legacyCheckIn(p, createdAt))
                : p,
          )
          .toList(),
      rounds: (json['rounds'] as List<dynamic>)
          .map((e) => RoundModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      gameMode: gameMode,
      raceTarget: raceTarget,
      tableRate: (json['tableRateCents'] as num?)?.toInt() ?? 0,
      pointValue:
          (json['pointValueCents'] as num?)?.toInt() ?? kDefaultPointValue,
      charges: [
        for (final c in json['chargesInCents'] as List<dynamic>? ?? const [])
          Charge.fromJson(c as Map<String, dynamic>),
      ],
    );
  }

  /// Adds [charge], or replaces the one with the same id.
  MatchModel withCharge(Charge charge) {
    final index = charges.indexWhere((c) => c.id == charge.id);
    return copyWith(
      charges: index < 0
          ? [...charges, charge]
          : ([...charges]..[index] = charge),
    );
  }

  MatchModel withoutCharge(String chargeId) => copyWith(
    charges: [
      for (final c in charges)
        if (c.id != chargeId) c,
    ],
  );

  /// Matches saved before check in existed have no sessions. Players added
  /// mid-match used their creation time as id, so it tells when they joined.
  static DateTime _legacyCheckIn(Player player, DateTime createdAt) {
    final micros = int.tryParse(player.id);
    if (micros == null) return createdAt;
    final joined = DateTime.fromMicrosecondsSinceEpoch(micros);
    return joined.isAfter(createdAt) ? joined : createdAt;
  }

  int scoreFor(String playerId) {
    return rounds.fold<int>(
      0,
      (sum, r) => sum + r.totalForPlayer(playerId),
    );
  }

  int lastDeltaFor(String playerId) {
    for (var i = rounds.length - 1; i >= 0; i--) {
      final round = rounds[i];
      for (final entry in round.entries) {
        if (entry.playerId == playerId) {
          return entry.delta;
        }
      }
    }
    return 0;
  }

  RoundModel? get currentRound =>
      rounds.isEmpty ? null : rounds.last;

  /// Whether the open round still has to add up to 0. A race never has to.
  bool get isRoundUnbalanced =>
      !isRaceMode && (currentRound?.roundTotal ?? 0) != 0;

  MatchModel ensureCurrentRound() {
    if (currentRound != null) return this;
    final newRound = RoundModel(index: 1, entries: [], createdAt: DateTime.now());
    return copyWith(rounds: [...rounds, newRound]);
  }
}

