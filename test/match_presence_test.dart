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

RoundModel _round(
  int index,
  int startedAt,
  Map<String, int> deltas, {
  int? changedAt,
}) =>
    RoundModel(
      index: index,
      createdAt: _at(startedAt),
      changedAt: changedAt == null ? null : _at(changedAt),
      entries: [
        for (final e in deltas.entries)
          RoundEntry(playerId: e.key, delta: e.value),
      ],
    );

/// A round with its first score at [from] and its last at [to].
RoundModel _scored(int from, int to) =>
    _round(1, from, {'a': 1, 'b': -1}, changedAt: to);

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
      ], rounds: [_scored(0, 60)]);
      expect(
        match.playTimeFor(match.players.first),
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

    test('a match is over when everyone is out', () {
      final match = _match([
        _player('a', [(0, 30)]),
        _player('b', [(10, 50)]),
      ], rounds: [_scored(0, 45)]);
      expect(match.effectiveEndTime, _at(45));
      expect(match.duration, const Duration(minutes: 45));
    });

    test('reopening an ended match counts the gap as a break', () {
      final match = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, 20)]),
      ], rounds: [_scored(0, 60)]).ended(_at(90)).resumed(_at(600)).copyWith(
        rounds: [_scored(0, 60), _scored(600, 610)],
      );

      expect(match.endedAt, isNull);
      expect(
        match.playTimeFor(match.players[0]),
        const Duration(minutes: 70),
      );
      expect(match.players[1].isCheckedOut, isTrue);
    });

    test('a break is not play time for those who left during it', () {
      final match = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, 110)]),
        _player('c', [(70, 110)]),
      ], rounds: [_scored(0, 60)]).ended(_at(110)).resumed(_at(150)).copyWith(
        rounds: [_scored(0, 60), _scored(160, 160)],
      );
      expect(match.duration, const Duration(minutes: 70));
      expect(
        match.players.map((p) => match.playTimeFor(p).inMinutes),
        [70, 60, 0],
      );
      expect(match.players.map((p) => p.isCheckedOut), [false, true, true]);
    });

    test('rounds saved without a time are played during their match', () {
      final json = _match(
        [
          _player('a', [(0, null)]),
        ],
        rounds: [
          _round(1, 5, {'a': 1}),
          _round(2, 10, {'a': 1}),
          _round(3, 15, {}),
        ],
        endedAt: _at(60),
      ).toJson();
      for (final round in json['rounds'] as List<dynamic>) {
        (round as Map<String, dynamic>).remove('createdAt');
      }
      final loaded = MatchModel.fromJson(json);
      expect(loaded.startedAt, _start);
      expect(loaded.duration, const Duration(minutes: 60));
      expect(MatchModel.fromJson(json..remove('endedAt')).startedAt, _start);
    });

    test('undoing an accidental end counts the time in between', () {
      final playing = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, 20)]),
      ], rounds: [_scored(0, 60)]);
      final ended = playing.ended(_at(60));
      expect(ended.duration, const Duration(minutes: 60));

      final undone = ended.resumed(_at(90), countGap: true);
      expect(undone.endedAt, isNull);
      final played = undone.copyWith(
        rounds: [...undone.rounds, _scored(90, 100)],
      );
      expect(played.duration, const Duration(minutes: 100));
    });

    test('ending an empty table uses the time the last player left', () {
      final match = _match([
        _player('a', [(0, 30)]),
      ]).autoEnded(_at(60));
      expect(match.endedAt, _at(30));
    });

    test('the clock stops at the last score without ending the game', () {
      final match = _match(
        [
          _player('a', [(0, null)]),
          _player('b', [(0, 10)]),
        ],
        rounds: [
          _round(1, 0, {'a': 1, 'b': -1}),
          _round(2, 15, {'a': 2, 'b': -2}, changedAt: 40),
          _round(3, 41, {}),
        ],
      );
      expect(match.effectiveEndTime, isNull);
      expect(match.durationAt(_at(600)), const Duration(minutes: 40));
      expect(
        match.playTimeFor(match.players[0], now: _at(600)),
        const Duration(minutes: 40),
      );
      expect(match.autoEnded(_at(600)).endedAt, _at(40));
    });

    test('the clock starts at the first score', () {
      final match = _match([
        _player('a', [(0, null)]),
        _player('b', [(0, 15)]),
        _player('c', [(30, null)]),
      ], rounds: [_scored(20, 25), _scored(26, 50)]);
      expect(match.startedAt, _at(20));
      expect(match.duration, const Duration(minutes: 30));
      expect(
        match.players.map((p) => match.playTimeFor(p).inMinutes),
        [30, 0, 20],
      );
      expect(MatchAnalytics.of(match).start, _at(20));
    });

    test('ending late does not add to a match', () {
      // Matches used to end at the time that was tapped.
      final match = _match(
        [
          _player('a', [(0, null)]),
        ],
        rounds: [_scored(10, 40)],
        endedAt: _at(90),
      );
      expect(match.effectiveEndTime, _at(40));
      expect(match.duration, const Duration(minutes: 30));
    });

    test('a match is idle an hour after its last score', () {
      final match = _match([
        _player('a', [(0, null)]),
      ], rounds: [_scored(0, 40)]);
      expect(match.isIdleAt(_at(100)), isFalse);
      expect(match.isIdleAt(_at(101)), isTrue);

      final ended = match.ended(_at(101));
      expect(ended.isIdleAt(_at(600)), isFalse);
      // Resuming counts too, or it would end again right away.
      for (final countGap in [true, false]) {
        final resumed = MatchModel.fromJson(
          ended.resumed(_at(200), countGap: countGap).toJson(),
        );
        expect(resumed.isIdleAt(_at(260)), isFalse);
        expect(resumed.isIdleAt(_at(261)), isTrue);
      }
    });

    test('checking in or out later does not move the clock on', () {
      final match = _match(
        [
          _player('a', [(0, null)]),
          _player('b', [(0, 30)]),
        ],
        rounds: [
          _round(1, 0, {'a': 1, 'b': -1}, changedAt: 20),
        ],
      );
      expect(match.durationAt(_at(600)), const Duration(minutes: 20));
    });

    test('rounds saved without a change time end when the next one opens', () {
      final match = _match(
        [
          _player('a', [(0, null)]),
        ],
        rounds: [
          _round(1, 0, {'a': 1}),
          _round(2, 25, {}),
        ],
      );
      expect(match.lastScoredAt, _at(25));
    });

    test('the clock stands still until the first score', () {
      final match = _match([
        _player('a', [(0, null)]),
      ]);
      expect(match.startedAt, isNull);
      expect(match.durationAt(_at(600)), Duration.zero);
      expect(match.isIdleAt(_at(600)), isFalse);
      expect(match.ended(_at(12)).endedAt, _at(12));
    });

    test('the time of a score change survives saving and loading', () {
      final loaded = MatchModel.fromJson(
        _match(
          [
            _player('a', [(0, null)]),
          ],
          rounds: [
            _round(1, 0, {'a': 1}, changedAt: 8),
          ],
        ).toJson(),
      );
      expect(loaded.lastScoredAt, _at(8));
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

    test('every round counts the same however long it took', () {
      final analytics = MatchAnalytics.of(
        _match(
          [
            _player('a', [(0, null)]),
            _player('b', [(0, null)]),
          ],
          rounds: [
            _round(1, 10, {'a': 1, 'b': -1}),
            _round(2, 12, {'a': 1, 'b': -1}),
            _round(3, 52, {'a': 1, 'b': -1}),
            _round(4, 60, {}),
          ],
        ),
      );
      expect(
        // Before the start, at each round's end, halfway round 2, and after.
        [0, 10, 12, 32, 52, 60, 90].map(
          (m) => analytics.roundsPlayedAt(_at(m)),
        ),
        [0, 0, 1, 1.5, 2, 3, 3],
      );
    });
  });
}
