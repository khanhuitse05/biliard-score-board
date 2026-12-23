import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/bill.dart';
import 'package:score_board/models/charge.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/play_session.dart';
import 'package:score_board/models/player.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/utils/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _start = DateTime(2026, 1, 1, 20);
DateTime _at(int minutes) => _start.add(Duration(minutes: minutes));

Player _player(String id, int from, int? to) => Player(
  id: id,
  name: id,
  color: Colors.blue,
  sessions: [
    PlaySession(checkIn: _at(from), checkOut: to == null ? null : _at(to)),
  ],
);

MatchModel _match(
  List<Player> players, {
  int fee = 6000,
  List<Charge> charges = const [],
  Map<String, int> scores = const {},
  int? pointValue,
  int lastScore = 60,
}) => MatchModel(
  id: 'm',
  createdAt: _start,
  players: players,
  rounds: [
    RoundModel(
      index: 1,
      createdAt: _start,
      // The clock stops at the last score.
      changedAt: _at(lastScore),
      entries: [
        for (final e in scores.entries)
          RoundEntry(playerId: e.key, delta: e.value),
      ],
    ),
  ],
  tableFee: fee,
  pointValue: pointValue ?? kDefaultPointValue,
  charges: charges,
);

const _beer = Charge(id: '1', playerId: 'a', label: 'Beer', amount: 2500);
const _rice = Charge(id: '2', playerId: 'a', label: 'Meal', amount: 4500);

void main() {
  group('bill', () {
    test('table fee is split by time played', () {
      final bill = Bill.of(
        _match(
          [_player('a', 0, null), _player('b', 0, 60)],
          fee: 12000,
          lastScore: 120,
        ),
      );
      expect(bill.tableFee, 12000);
      expect(bill.players.map((p) => p.tableShare), [8000, 4000]);
    });

    test('table fee is the same however long the game takes', () {
      for (final minutes in [0, 1, 60, 150]) {
        final bill = Bill.of(
          _match([
            _player('a', 0, null),
            _player('b', 0, null),
          ], lastScore: minutes),
        );
        expect(bill.tableFee, 6000, reason: '$minutes minutes');
        expect(bill.players.map((p) => p.tableShare), [3000, 3000]);
      }
    });

    test('shares always add up to the fee', () {
      for (var minutes = 1; minutes < 300; minutes += 7) {
        final bill = Bill.of(
          _match([
            _player('a', 0, null),
            _player('b', 0, null),
            _player('c', minutes ~/ 2, null),
          ], fee: 1000, lastScore: minutes),
        );
        final shares = bill.players.fold(0, (sum, p) => sum + p.tableShare);
        expect(shares, bill.tableFee, reason: '$minutes minutes');
      }
    });

    test('items are owed by the player who had them', () {
      final bill = Bill.of(
        _match([
          _player('a', 0, null),
          _player('b', 0, null),
        ], charges: [_beer, _rice]),
        now: _at(60),
      );
      expect(bill.players.map((p) => p.total), [10000, 3000]);
      expect(bill.total, 13000);
    });

    test('each point moves 10 dollars between players by default', () {
      final bill = Bill.of(
        _match(
          [_player('a', 0, null), _player('b', 0, null)],
          charges: [_beer],
          scores: {'a': 4, 'b': -4},
        ),
        now: _at(60),
      );
      expect(bill.players.map((p) => p.pointsCost), [-4000, 4000]);
      // 30 for the table each. A also drank for 25, but won 40.
      expect(bill.players.map((p) => p.total), [1500, 7000]);
      expect(bill.total, 8500);
      expect(bill.pointsBalanced, isTrue);
    });

    test('point value can be changed or turned off', () {
      Bill billAt(int value) => Bill.of(
        _match(
          [_player('a', 0, null), _player('b', 0, null)],
          fee: 0,
          scores: {'a': 3, 'b': -2},
          pointValue: value,
        ),
        now: _at(60),
      );
      expect(billAt(250).players.map((p) => p.total), [-750, 500]);
      expect(billAt(250).pointsBalanced, isFalse);
      expect(billAt(0).players.map((p) => p.total), [0, 0]);
    });

    test('the table can be free', () {
      final bill = Bill.of(
        _match([_player('a', 0, null)], fee: 0, charges: [_beer]),
        now: _at(60),
      );
      expect(bill.tableFee, 0);
      expect(bill.total, 2500);
    });
  });

  test('charges can be changed and survive saving', () {
    final match = _match([_player('a', 0, null)])
        .withCharge(_beer)
        .withCharge(_rice)
        .withCharge(
          const Charge(id: '1', playerId: 'a', label: 'Tea', amount: 1000),
        )
        .withoutCharge('2');
    final loaded = MatchModel.fromJson(match.toJson());
    expect(loaded.tableFee, 6000);
    expect(loaded.charges.single.label, 'Tea');
    expect(loaded.charges.single.amount, 1000);
  });

  test('older matches priced per hour keep the fee that came to', () {
    final json = _match(
      [_player('a', 0, 90), _player('b', 0, 60)],
      fee: 0,
    ).toJson()..['tableRateCents'] = 6000;
    final loaded = MatchModel.fromJson(json);
    expect(loaded.tableFee, 9000);
    expect(MatchModel.fromJson(loaded.toJson()).tableFee, 9000);
  });

  test('older matches priced per hour cost nothing until played', () {
    final match = MatchModel.createDefault();
    final json = match
        .copyWith(
          createdAt: _start,
          players: [_player('a', 0, null), _player('b', 30, null)],
        )
        .toJson()
      ..['tableRateCents'] = 6000;
    expect(MatchModel.fromJson(json).tableFee, 0);
  });

  test('older matches use the default point value', () {
    final json = _match([_player('a', 0, null)]).toJson()
      ..remove('pointValueCents');
    expect(MatchModel.fromJson(json).pointValue, 1000);
  });

  test('money reads as dollars', () {
    expect(
      [1000, 250, -3000, 0, 123456].map(formatMoney),
      [r'$10', r'$2.50', r'-$30', r'$0', r'$1,234.56'],
    );
    expect([1000, -250, 0].map(formatMoneyDelta), [r'+$10', r'-$2.50', r'$0']);
  });

  group('board', () {
    late MatchBoardCubit cubit;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      cubit = MatchBoardCubit();
      await cubit.load();
      // A game without scores would not be kept.
      await cubit.updateMatch(
        cubit.state.currentMatch!.copyWith(
          rounds: [
            RoundModel(
              index: 1,
              createdAt: DateTime.now(),
              entries: [
                RoundEntry(playerId: 'p1', delta: 1),
                RoundEntry(playerId: 'p2', delta: -1),
              ],
            ),
          ],
        ),
      );
    });
    tearDown(() => cubit.close());

    test('a new game stops the old clock and keeps the point value', () async {
      final oldId = cubit.state.currentMatch!.id;
      await cubit.editMatch(
        oldId,
        (m) => m.copyWith(tableFee: 6000, pointValue: 500),
      );
      await cubit.newMatch();

      final old = cubit.state.matches.firstWhere((m) => m.id == oldId);
      expect(old.endedAt, isNotNull);
      expect(cubit.state.currentMatch!.id, isNot(oldId));
      expect(old.tableFee, 6000);
      expect(cubit.state.currentMatch!.tableFee, 0);
      expect(cubit.state.currentMatch!.pointValue, 500);
      expect(cubit.state.currentMatch!.charges, isEmpty);
    });

    test('charging an old game leaves the board alone', () async {
      final stale = cubit.state.currentMatch!;
      await cubit.newMatch();
      final currentId = cubit.state.currentMatch!.id;
      await cubit.editMatch(stale.id, (m) => m.withCharge(_beer));
      expect(cubit.state.currentMatch!.id, currentId);

      // History hands back the version it was opened with.
      cubit.selectMatch(stale);
      expect(cubit.state.currentMatch!.charges, hasLength(1));
    });
  });
}
