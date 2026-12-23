import 'match.dart';
import 'player.dart';

/// One player's results over many games of the same mode.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.name,
    this.games = 0,
    this.wins = 0,
    this.points = 0,
    this.money = 0,
    this.playTime = Duration.zero,
  });

  final String name;
  final int games;
  final int wins;

  /// Đánh Đền points, or racks won in a race.
  final int points;

  /// Won or lost on points in cents, without the table fee and charges.
  final int money;
  final Duration playTime;

  double get winRate => games == 0 ? 0 : wins / games;
}

/// Adds up the results of everyone in [matches] of one [mode], in no
/// particular order.
///
/// Only games with a result count: an ended Đánh Đền game with scores, or a
/// race that somebody won. Games do not share player ids, so players are
/// matched by name.
List<LeaderboardEntry> leaderboardOf(
  Iterable<MatchModel> matches,
  GameMode mode,
) {
  final entries = <String, LeaderboardEntry>{};
  for (final match in matches) {
    if (match.gameMode != mode || !_hasResult(match)) continue;

    final byName = <String, List<Player>>{};
    for (final player in match.players) {
      if (_isPlaceholder(player.name) || !_tookPart(match, player)) continue;
      byName.putIfAbsent(_keyOf(player.name), () => []).add(player);
    }
    for (final MapEntry(:key, value: players) in byName.entries) {
      final score = players.fold(0, (sum, p) => sum + match.scoreFor(p.id));
      final won = match.isRaceMode
          ? players.any((p) => p.id == match.raceWinner!.id)
          : score > 0;
      final before = entries[key] ?? LeaderboardEntry(name: key);
      entries[key] = LeaderboardEntry(
        // Matches are oldest first, so this ends up as the latest spelling.
        name: players.last.name.trim(),
        games: before.games + 1,
        wins: before.wins + (won ? 1 : 0),
        points: before.points + score,
        money: before.money + (match.isRaceMode ? 0 : score * match.pointValue),
        playTime:
            before.playTime +
            (match.isRaceMode
                ? match.duration
                : players.fold(
                    Duration.zero,
                    (sum, p) => sum + match.playTimeFor(p),
                  )),
      );
    }
  }
  return entries.values.toList();
}

String _keyOf(String name) => name.trim().toLowerCase();

/// "Player 1" can be somebody else in every game.
bool _isPlaceholder(String name) =>
    RegExp(r'^player \d+$').hasMatch(_keyOf(name));

bool _hasResult(MatchModel match) => match.isRaceMode
    ? match.raceWinner != null
    : match.effectiveEndTime != null &&
          // Left half way through a round, so points are missing.
          !match.isRoundUnbalanced &&
          match.players.any((p) => _tookPart(match, p));

/// Everyone ticked in the default names joins a new game, including those who
/// are not there. They never score.
bool _tookPart(MatchModel match, Player player) =>
    match.isRaceMode ||
    match.rounds.any((r) => r.totalForPlayer(player.id) != 0);
