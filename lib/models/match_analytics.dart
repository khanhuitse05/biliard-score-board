import 'match.dart';
import 'player.dart';

/// Every player's running score right after one round.
class RoundPoint {
  const RoundPoint({
    required this.roundIndex,
    required this.time,
    required this.scores,
    required this.deltas,
  });

  final int roundIndex;
  final DateTime time;
  final Map<String, int> scores;
  final Map<String, int> deltas;
}

class PlayerStats {
  const PlayerStats({
    required this.player,
    required this.score,
    required this.playTime,
    required this.bestRound,
    required this.worstRound,
    required this.longestWinStreak,
  });

  final Player player;
  final int score;
  final Duration playTime;
  final int bestRound;
  final int worstRound;
  final int longestWinStreak;

  /// Points per hour at the table, or null when the time played is too short
  /// for the rate to mean anything.
  double? get scorePerHour => playTime < const Duration(minutes: 10)
      ? null
      : score / (playTime.inSeconds / Duration.secondsPerHour);
}

/// Figures derived from a Đánh Đền match.
class MatchAnalytics {
  const MatchAnalytics._({
    required this.start,
    required this.end,
    required this.isOver,
    required this.points,
    required this.stats,
  });

  factory MatchAnalytics.of(MatchModel match, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final matchEnd = match.effectiveEndTime ?? clock;
    final players = match.players;

    final points = <RoundPoint>[];
    final running = {for (final p in players) p.id: 0};
    for (var i = 0; i < match.rounds.length; i++) {
      final round = match.rounds[i];
      if (round.entries.every((e) => e.delta == 0)) continue;
      final deltas = {for (final p in players) p.id: round.totalForPlayer(p.id)};
      deltas.forEach((id, delta) => running[id] = running[id]! + delta);
      points.add(
        RoundPoint(
          roundIndex: round.index,
          // A round ends when the next one is opened.
          time: i + 1 < match.rounds.length
              ? match.rounds[i + 1].createdAt
              : matchEnd,
          scores: Map.of(running),
          deltas: deltas,
        ),
      );
    }

    var end = matchEnd;
    if (points.isNotEmpty && points.last.time.isAfter(end)) {
      end = points.last.time;
    }

    return MatchAnalytics._(
      start: match.createdAt,
      end: end,
      isOver: match.effectiveEndTime != null,
      points: points,
      stats: [for (final p in players) _statsFor(p, match, points, clock)],
    );
  }

  final DateTime start;
  final DateTime end;

  /// Whether the match has ended, as opposed to still being played.
  final bool isOver;
  final List<RoundPoint> points;
  final List<PlayerStats> stats;

  static PlayerStats _statsFor(
    Player player,
    MatchModel match,
    List<RoundPoint> points,
    DateTime now,
  ) {
    var best = 0, worst = 0, streak = 0, longest = 0;
    for (final point in points) {
      final delta = point.deltas[player.id]!;
      if (delta == 0 && !_wasPresent(player, point.time)) continue;
      if (delta > best) best = delta;
      if (delta < worst) worst = delta;
      if (delta > 0) {
        streak++;
        if (streak > longest) longest = streak;
      } else {
        streak = 0;
      }
    }
    return PlayerStats(
      player: player,
      score: match.scoreFor(player.id),
      playTime: match.playTimeFor(player, now: now),
      bestRound: best,
      worstRound: worst,
      longestWinStreak: longest,
    );
  }

  static bool _wasPresent(Player player, DateTime time) => player.sessions.any(
    (s) =>
        !s.checkIn.isAfter(time) &&
        (s.checkOut == null || !s.checkOut!.isBefore(time)),
  );
}
