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

/// How the scores of a Đánh Đền match moved over time.
class MatchAnalytics {
  const MatchAnalytics._({
    required this.start,
    required this.end,
    required this.points,
    required this.players,
  });

  factory MatchAnalytics.of(MatchModel match, {DateTime? now}) {
    final matchEnd = match.clockAt(now ?? DateTime.now());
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
      start: match.startedAt ?? match.createdAt,
      end: end,
      points: points,
      players: players,
    );
  }

  final DateTime start;
  final DateTime end;
  final List<RoundPoint> points;
  final List<Player> players;
}
