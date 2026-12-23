import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'charge.dart';
import 'color.dart';
import 'play_session.dart';
import 'player.dart';
import 'round.dart';

/// What a point is worth unless changed, in cents.
const kDefaultPointValue = 1000;

/// How long after its last score a match still counts as being played.
const kIdleLimit = Duration(hours: 1);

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
    this.resumedAt,
    required this.players,
    required this.rounds,
    this.gameMode = GameMode.zeroSum,
    this.raceTarget = 7,
    this.tableFee = 0,
    this.pointValue = kDefaultPointValue,
    this.charges = const [],
  });

  final String id;
  final DateTime createdAt;

  /// When the match was ended: the time it was done by hand, or the last score
  /// of a match that was left. See [effectiveEndTime] for where the clock ends.
  final DateTime? endedAt;

  /// When the match was last reopened after it had ended.
  final DateTime? resumedAt;
  final List<Player> players;
  final List<RoundModel> rounds;
  final GameMode gameMode;
  final int raceTarget;

  /// Price of the table for the whole match in cents, or 0 when it is not
  /// charged.
  final int tableFee;

  /// What each point is worth in cents, or 0 when not playing for money.
  final int pointValue;

  /// Items players owe besides the table, oldest first.
  final List<Charge> charges;

  /// When the clock started: at the first score, since a game is often opened
  /// before anyone plays. Null before that. A race counts from its creation.
  DateTime? get startedAt {
    if (isRaceMode) return createdAt;
    // The first round is created together with the first score.
    final index = rounds.indexWhere(_isScored);
    return index < 0 ? null : rounds[index].createdAt;
  }

  /// When a score last changed. Null before the first score.
  DateTime? get lastScoredAt {
    final index = rounds.lastIndexWhere(_isScored);
    if (index < 0) return null;
    final round = rounds[index];
    if (round.changedAt != null) return round.changedAt;
    // Without a time of its own, a round ended when the next one was opened,
    // or with the game.
    return index + 1 < rounds.length
        ? rounds[index + 1].createdAt
        : _stoppedAt ?? round.createdAt;
  }

  /// Whether any round has points. Totals can be 0 in a game that was played,
  /// and a round whose points were all taken back counts as not played.
  bool get hasScores =>
      rounds.any((round) => round.entries.any((e) => e.delta != 0));

  static bool _isScored(RoundModel round) =>
      round.changedAt != null || round.entries.any((e) => e.delta != 0);

  /// When the match was ended, or the last player left the table.
  DateTime? get _stoppedAt {
    if (endedAt != null) return endedAt;
    if (isRaceMode ||
        players.isEmpty ||
        !players.every((p) => p.isCheckedOut)) {
      return null;
    }
    return players
        .map((p) => p.sessions.last.checkOut!)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  /// When the match ended for certain, or null while it can still go on. A
  /// Đánh Đền match ends with its last score, however late it was stopped.
  DateTime? get effectiveEndTime {
    if (isRaceMode) {
      return endedAt ?? (raceWinner == null ? null : rounds.last.createdAt);
    }
    final stopped = _stoppedAt;
    return stopped == null ? null : lastScoredAt ?? stopped;
  }

  /// Where the clock stands at [now]. Nobody has to end a Đánh Đền match for
  /// its clock to stop: it only counts up to the last score.
  DateTime clockAt(DateTime now) =>
      effectiveEndTime ?? (isRaceMode ? null : lastScoredAt) ?? now;

  /// Whether the match was left without ending it: the last score, or resuming
  /// it, was more than [kIdleLimit] ago.
  bool isIdleAt(DateTime now) {
    final scored = lastScoredAt;
    if (endedAt != null || scored == null) return false;
    final resumed = resumedAt;
    final active = resumed != null && resumed.isAfter(scored)
        ? resumed
        : scored;
    return now.difference(active) > kIdleLimit;
  }

  /// How long [player] has been at the table, breaks excluded.
  Duration playTimeFor(Player player, {DateTime? now}) =>
      _playTimeOf(player.sessions, now ?? DateTime.now());

  /// Time between the first and last score during which at least one of the
  /// [sessions] was running.
  Duration _playTimeOf(Iterable<PlaySession> sessions, DateTime now) {
    final start = startedAt;
    if (start == null) return Duration.zero;
    return _unionOf(sessions, from: start, to: clockAt(now));
  }

  /// Time from [from] up to [to] during which at least one of the [sessions]
  /// was running.
  static Duration _unionOf(
    Iterable<PlaySession> sessions, {
    required DateTime from,
    required DateTime to,
  }) {
    final sorted = [...sessions]
      ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
    var total = Duration.zero;
    var coveredUntil = from;
    for (final session in sorted) {
      final checkOut = session.checkOut;
      final end = checkOut == null || checkOut.isAfter(to) ? to : checkOut;
      final start = coveredUntil.isAfter(session.checkIn)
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

  /// Ends the match by hand. The clock still ends at the last score.
  MatchModel ended(DateTime now) =>
      endedAt != null ? this : copyWith(endedAt: now);

  /// Ends a match that nobody ended, at its last score.
  MatchModel autoEnded(DateTime now) =>
      ended(lastScoredAt ?? effectiveEndTime ?? now);

  /// Reopens an ended match, so play can continue from [now].
  ///
  /// The time since the last score is a break, also for those who checked out
  /// during it, unless [countGap] says it was played all along.
  MatchModel resumed(DateTime now, {bool countGap = false}) {
    final end = effectiveEndTime;
    if (endedAt == null || end == null || isRaceMode) return this;
    return copyWith(
      clearEndedAt: true,
      resumedAt: now,
      players: [
        for (final p in players)
          if (countGap)
            p
          else if (p.isCheckedOut)
            p.leftBy(end)
          else
            p.leftBy(end).checkedIn(now),
      ],
    );
  }

  Duration get duration => durationAt(DateTime.now());

  /// Length of the match from [startedAt] up to [clockAt] the time [now].
  Duration durationAt(DateTime now) {
    if (!isRaceMode) {
      return _playTimeOf(players.expand((p) => p.sessions), now);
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

  /// Who leads a race with at least [raceTarget] racks. Lowering the target can
  /// leave both players past it. When they are level, the next rack decides.
  Player? get raceWinner {
    if (!isRaceMode) return null;
    Player? leader;
    var best = raceTarget - 1;
    for (final player in players) {
      final score = scoreFor(player.id);
      if (score > best) {
        leader = player;
        best = score;
      } else if (score == best) {
        leader = null;
      }
    }
    return leader;
  }

  static String _nameAt(List<String> names, int index) =>
      index < names.length ? names[index] : 'Player ${index + 1}';

  /// Starts with everyone in [names], topped up to two players.
  factory MatchModel.createDefault({
    List<String> names = const [],
    int pointValue = kDefaultPointValue,
  }) {
    final now = DateTime.now();
    return MatchModel(
      id: now.microsecondsSinceEpoch.toString(),
      createdAt: now,
      gameMode: GameMode.zeroSum,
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
    DateTime? resumedAt,
    List<Player>? players,
    List<RoundModel>? rounds,
    GameMode? gameMode,
    int? raceTarget,
    int? tableFee,
    int? pointValue,
    List<Charge>? charges,
  }) {
    return MatchModel(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      endedAt: clearEndedAt ? null : (endedAt ?? this.endedAt),
      resumedAt: resumedAt ?? this.resumedAt,
      players: players ?? this.players,
      rounds: rounds ?? this.rounds,
      gameMode: gameMode ?? this.gameMode,
      raceTarget: raceTarget ?? this.raceTarget,
      tableFee: tableFee ?? this.tableFee,
      pointValue: pointValue ?? this.pointValue,
      charges: charges ?? this.charges,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'createdAt': createdAt.toIso8601String(),
      if (endedAt != null) 'endedAt': endedAt!.toIso8601String(),
      if (resumedAt != null) 'resumedAt': resumedAt!.toIso8601String(),
      'players': players.map((p) => p.toJson()).toList(growable: false),
      'rounds': rounds.map((r) => r.toJson()).toList(growable: false),
      'gameMode': gameMode.name,
      'raceTarget': raceTarget,
      if (tableFee > 0) 'tableFeeCents': tableFee,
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
    final resumedAt = json['resumedAt'] as String?;

    final createdAt = DateTime.parse(json['createdAt'] as String);

    final match = MatchModel(
      id: json['id'] as String,
      createdAt: createdAt,
      endedAt: endedAt,
      resumedAt: resumedAt == null ? null : DateTime.parse(resumedAt),
      players: (json['players'] as List<dynamic>)
          .map((e) => Player.fromJson(e as Map<String, dynamic>))
          .map(
            (p) => gameMode == GameMode.zeroSum && p.sessions.isEmpty
                ? p.checkedIn(_legacyCheckIn(p, createdAt))
                : p,
          )
          .toList(),
      rounds: [
        for (final (i, e) in (json['rounds'] as List<dynamic>).indexed)
          RoundModel.fromJson(
            e as Map<String, dynamic>,
            // The oldest saved rounds have no time. They were played somewhere
            // between the start and the end of the match.
            unknownTime: i == 0 ? createdAt : endedAt ?? createdAt,
          ),
      ],
      gameMode: gameMode,
      raceTarget: raceTarget,
      tableFee: (json['tableFeeCents'] as num?)?.toInt() ?? 0,
      pointValue:
          (json['pointValueCents'] as num?)?.toInt() ?? kDefaultPointValue,
      charges: [
        for (final c in json['chargesInCents'] as List<dynamic>? ?? const [])
          Charge.fromJson(c as Map<String, dynamic>),
      ],
    );
    // The table used to be priced per hour. Keep the fee that came to.
    final oldRate = (json['tableRateCents'] as num?)?.toInt() ?? 0;
    // Nobody played yet, so the time it has been open for costs nothing.
    final isUnplayed = match._stoppedAt == null && match.lastScoredAt == null;
    if (oldRate == 0 || isUnplayed) return match;
    return match.copyWith(
      tableFee:
          (oldRate * match._oldDuration.inSeconds / Duration.secondsPerHour)
              .round(),
    );
  }

  /// Length of the match as it was when the table was priced per hour: from
  /// the first check in, up to when it was stopped or anything last happened.
  Duration get _oldDuration {
    final sessions = [for (final p in players) ...p.sessions];
    final end =
        _stoppedAt ??
        [
          lastScoredAt ?? createdAt,
          for (final s in sessions) s.checkOut ?? s.checkIn,
        ].reduce((a, b) => a.isAfter(b) ? a : b);
    return _unionOf(
      sessions,
      from: DateTime.fromMillisecondsSinceEpoch(0),
      to: end,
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

  /// Whether [playerId] can leave without a trace. Removing someone with points
  /// or charges would silently drop money they owe or are owed.
  bool canRemove(String playerId) =>
      charges.every((c) => c.playerId != playerId) &&
      rounds.every((r) => r.totalForPlayer(playerId) == 0);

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

  /// Corrects the points of the round with [index], given by player id. Its
  /// times stay, so the clock does not move.
  MatchModel withRoundScores(int index, Map<String, int> scores) => copyWith(
    rounds: [
      for (final round in rounds)
        if (round.index != index)
          round
        else
          RoundModel(
            index: round.index,
            createdAt: round.createdAt,
            changedAt: round.changedAt,
            entries: [
              for (final MapEntry(key: id, value: delta) in scores.entries)
                RoundEntry(playerId: id, delta: delta),
            ],
          ),
    ],
  );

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

