import 'charge.dart';
import 'match.dart';
import 'player.dart';

/// What one player owes. All amounts are in cents.
class PlayerBill {
  const PlayerBill({
    required this.player,
    required this.playTime,
    required this.tableShare,
    required this.score,
    required this.pointsCost,
    required this.charges,
  });

  final Player player;
  final Duration playTime;
  final int tableShare;
  final int score;

  /// Money lost on points, negative when the player won some.
  final int pointsCost;
  final List<Charge> charges;

  /// What the player pays, or gets back when negative.
  int get total =>
      charges.fold(tableShare + pointsCost, (sum, c) => sum + c.amount);
}

/// What a match costs, and how much of it each player owes.
class Bill {
  const Bill._({
    required this.duration,
    required this.tableFee,
    required this.players,
    required this.pointsBalanced,
  });

  /// The table fee is the hourly rate times the time the table was in use.
  /// Players share it in proportion to how long each of them played. Points
  /// only move money between players.
  factory Bill.of(MatchModel match, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final duration = match.durationAt(clock);
    final tableFee =
        (match.tableRate * duration.inSeconds / Duration.secondsPerHour)
            .round();
    final playTimes = [
      for (final p in match.players) match.playTimeFor(p, now: clock),
    ];
    final shares = _split(tableFee, [for (final t in playTimes) t.inSeconds]);

    return Bill._(
      duration: duration,
      tableFee: tableFee,
      pointsBalanced:
          match.players.fold(0, (sum, p) => sum + match.scoreFor(p.id)) == 0,
      players: [
        for (final (i, player) in match.players.indexed)
          PlayerBill(
            player: player,
            playTime: playTimes[i],
            tableShare: shares[i],
            score: match.scoreFor(player.id),
            pointsCost: -match.scoreFor(player.id) * match.pointValue,
            charges: [
              for (final c in match.charges)
                if (c.playerId == player.id) c,
            ],
          ),
      ],
    );
  }

  final Duration duration;
  final int tableFee;
  final List<PlayerBill> players;

  /// False while a round is half entered, or after a player with points was
  /// removed. Winnings and losses do not match up then.
  final bool pointsBalanced;

  /// Table fee and items together. Points cancel out between players.
  int get total => players.fold(
    tableFee,
    (sum, p) => p.charges.fold(sum, (s, c) => s + c.amount),
  );

  /// Splits [units] by [weights] into whole numbers that add up to exactly
  /// [units]. The leftovers go to the largest remainders.
  static List<int> _split(int units, List<int> weights) {
    final totalWeight = weights.fold(0, (sum, w) => sum + w);
    if (totalWeight == 0) return List.filled(weights.length, 0);

    final shares = [for (final w in weights) units * w ~/ totalWeight];
    final byRemainder = List.generate(weights.length, (i) => i)
      ..sort((a, b) {
        final order = (units * weights[b] % totalWeight).compareTo(
          units * weights[a] % totalWeight,
        );
        return order != 0 ? order : a.compareTo(b);
      });
    final left = units - shares.fold<int>(0, (sum, s) => sum + s);
    for (final i in byRemainder.take(left)) {
      shares[i]++;
    }
    return shares;
  }
}
