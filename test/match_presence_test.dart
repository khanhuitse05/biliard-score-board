import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/match_analytics.dart';
import 'package:score_board/models/play_session.dart';
import 'package:score_board/models/player.dart';
import 'package:score_board/models/round.dart';

final _start = DateTime(2026, 1, 1, 20);
DateTime _at(int minutes) => _start.add(Duration(minutes: minutes));

Player _player(String id, List<(int, int?)> sessions) => Player(
  id: id,
  name: id.toUpperCase(),
  color: Colors.blue,
  sessions: [
    for (final (from, to) in sessions)
      PlaySession(checkIn: _at(from), checkOut: to == null ? null : _at(to)),
  ],
);

RoundModel _round(int index, int startedAt, Map<String, int> deltas) =>
    RoundModel(
      index: index,
      createdAt: _at(startedAt),
      entries: [
        for (final e in deltas.entries)
          RoundEntry(playerId: e.key, delta: e.value),
      ],
    );

MatchModel _match(
  List<Player> players, {
  List<RoundModel> rounds = const [],
  DateTime? endedAt,
}) => MatchModel(
  id: 'm',
  createdAt: _start,
  endedAt: endedAt,
  players: players,
  rounds: rounds,
);

void main() {
  group('check in and out', () {
    test('play time excludes breaks', () {
      final match = _match([
        _player('a', [(0, 30), (45, null)]),
      ]);
      expect(
        match.playTimeFor(match.players.first, now: _at(60)),
        const Duration(minutes: 45),
      );
    });

    test('toggling opens and closes only that player', () {
      var match = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, null)]),
      ]);
      match = match.togglePresence('a', _at(10));
      expect(match.players[0].isCheckedOut, isTrue);
      expect(match.players[1].isCheckedOut, isFalse);

      match = match.togglePresence('a', _at(25));
      expect(match.players[0].isCheckedOut, isFalse);
      expect(match.players[0].sessions, hasLength(2));
    });

    test('match time stops when everyone is out', () {
      final match = _match([
        _player('a', [(0, 30)]),
        _player('b', [(10, 50)]),
      ]);
      expect(match.effectiveEndTime, _at(50));
      expect(match.duration, const Duration(minutes: 50));
    });

    test('reopening an ended match counts the gap as a break', () {
      final match = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, 20)]),
      ], endedAt: _at(60)).resumed(_at(600));

      expect(match.endedAt, isNull);
      expect(
        match.playTimeFor(match.players[0], now: _at(610)),
        const Duration(minutes: 70),
      );
      expect(match.players[1].isCheckedOut, isTrue);
    });

    test('undoing an accidental end counts the time in between', () {
      final playing = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, 20)]),
      ]);
      final ended = playing.ended(_at(60));
      expect(ended.durationAt(_at(90)), const Duration(minutes: 60));

      final undone = ended.resumed(_at(90), countGap: true);
      expect(undone.endedAt, isNull);
      expect(undone.durationAt(_at(100)), const Duration(minutes: 100));
    });

    test('ending an empty table uses the time the last player left', () {
      final match = _match([
        _player('a', [(0, 30)]),
      ]).ended(_at(60));
      expect(match.endedAt, _at(30));
    });

    test('sessions survive saving and loading', () {
      final loaded = MatchModel.fromJson(
        _match([
          _player('a', [(0, 30), (45, null)]),
        ]).toJson(),
      );
      final sessions = loaded.players.single.sessions;
      expect(sessions, hasLength(2));
      expect(sessions.first.checkOut, _at(30));
      expect(sessions.last.isOpen, isTrue);
    });

    test('matches saved before check in existed still load', () {
      final joined = _at(15);
      final loaded = MatchModel.fromJson(
        _match([
          _player('p1', []),
          _player('${joined.microsecondsSinceEpoch}', []),
        ]).toJson(),
      );
      expect(loaded.players[0].sessions.single.checkIn, _start);
      expect(loaded.players[1].sessions.single.checkIn, joined);
    });
  });

  group('analytics', () {
    final match = _match(
      [
        _player('a', [(0, null)]),
        _player('b', [(0, null)]),
        _player('c', [(0, 25)]),
      ],
      rounds: [
        _round(1, 0, {'a': 5, 'b': -2, 'c': -3}),
        _round(2, 10, {'a': 1, 'b': -1}),
        _round(3, 20, {'a': -9, 'b': 9}),
        _round(4, 30, {}),
      ],
    );
    final analytics = MatchAnalytics.of(match, now: _at(60));

    test('scores accumulate at the time each round ended', () {
      expect(analytics.points.map((p) => p.time), [_at(10), _at(20), _at(30)]);
      expect(analytics.points.map((p) => p.scores['a']), [5, 6, -3]);
    });

    test('a win streak survives rounds the player was away for', () {
      final away = MatchAnalytics.of(
        _match(
          [
            _player('a', [(0, 10), (25, null)]),
            _player('b', [(0, null)]),
            _player('c', [(0, null)]),
          ],
          rounds: [
            _round(1, 0, {'a': 2, 'b': -2}),
            _round(2, 10, {'b': 1, 'c': -1}),
            _round(3, 20, {'a': 3, 'c': -3}),
            _round(4, 30, {}),
          ],
        ),
        now: _at(40),
      );
      // Round 2 ends at 20, between the two visits.
      expect(away.stats.first.longestWinStreak, 2);
    });

    test('finds best, worst, streak and rate', () {
      final a = analytics.stats.first;
      expect((a.bestRound, a.worstRound, a.longestWinStreak), (5, -9, 2));
      expect(a.scorePerHour, -3);
    });

    test('a player has no hourly rate until enough time has passed', () {
      final empty = MatchAnalytics.of(
        _match([
          _player('a', [(0, null)]),
        ]),
        now: _at(5),
      );
      expect(empty.stats.single.scorePerHour, isNull);
    });
  });
}
