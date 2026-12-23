import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/leaderboard.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/play_session.dart';
import 'package:score_board/models/player.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/screens/history_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _start = DateTime(2026, 1, 1, 20);
var _nextId = 0;

/// A one hour game. Each round lists the points of [names] in order.
MatchModel _game(
  List<String> names,
  List<List<int>> rounds, {
  GameMode mode = GameMode.zeroSum,
  int pointValue = 1000,
  int raceTarget = 2,
  bool ended = true,
}) {
  final end = _start.add(const Duration(hours: 1));
  final isRace = mode == GameMode.raceToRacks;
  return MatchModel(
    id: 'game${_nextId++}',
    createdAt: _start,
    endedAt: ended ? end : null,
    gameMode: mode,
    raceTarget: raceTarget,
    pointValue: pointValue,
    players: [
      for (final (i, name) in names.indexed)
        Player(
          id: 'p$i',
          name: name,
          color: Colors.blue,
          sessions: [if (!isRace) PlaySession(checkIn: _start)],
        ),
    ],
    rounds: [
      for (final (i, round) in rounds.indexed)
        RoundModel(
          index: i + 1,
          createdAt: _start,
          entries: [
            for (final (p, delta) in round.indexed)
              RoundEntry(playerId: 'p$p', delta: delta),
          ],
        ),
    ],
  );
}

Map<String, LeaderboardEntry> _board(
  List<MatchModel> matches, [
  GameMode mode = GameMode.zeroSum,
]) => {for (final e in leaderboardOf(matches, mode)) e.name: e};

void main() {
  test('results add up over games, whatever a point was worth', () {
    final board = _board([
      _game(['Bino', 'Damy'], [
        [3, -3],
        [-1, 1],
      ]),
      _game(['Damy', 'Bino'], [
        [5, -5],
      ], pointValue: 200),
    ]);
    final bino = board['Bino']!;
    expect(bino.points, -3);
    expect(bino.money, 2 * 1000 - 5 * 200);
    expect(bino.games, 2);
    expect(bino.winRate, 0.5);
    expect(bino.playTime, const Duration(hours: 2));
    expect(board['Damy']!.points, 3);
    expect(board['Damy']!.money, -1000);
  });

  test('names match in any case, and the latest spelling shows', () {
    final board = _board([
      _game(['bino', 'Damy'], [
        [1, -1],
      ]),
      _game(['Bino ', 'Damy'], [
        [1, -1],
      ]),
    ]);
    expect(board.keys, ['Bino', 'Damy']);
    expect(board['Bino']!.games, 2);
  });

  test('a game left half way through a round is left out', () {
    final board = _board([
      _game(['Bino', 'Damy'], [
        [1, -1],
        [5, 0],
      ]),
    ]);
    expect(board, isEmpty);
  });

  test('two players with one name count as one, in one game', () {
    final board = _board([
      _game(['Bino', 'Bino', 'Damy'], [
        [3, -1, -2],
      ]),
    ]);
    expect(board['Bino']!.games, 1);
    expect(board['Bino']!.points, 2);
  });

  test('games without a result and unnamed players are left out', () {
    final board = _board([
      _game(['Bino', 'Damy'], [
        [9, -9],
      ], ended: false),
      _game(['Bino', 'Damy'], [
        [0, 0],
      ]),
      _game(['Bino', 'Player 2', 'James'], [
        [1, -1, 0],
      ]),
    ]);
    // James was in the last game, but never took part.
    expect(board.keys, ['Bino']);
    expect(board['Bino']!.points, 1);
    expect(board['Bino']!.games, 1);
  });

  test('races count apart, once somebody won', () {
    final matches = [
      _game(['Bino', 'Damy'], [
        [1, 0],
        [0, 1],
        [1, 0],
      ], mode: GameMode.raceToRacks),
      _game(['Bino', 'Damy'], [
        [0, 1],
      ], mode: GameMode.raceToRacks),
    ];
    expect(_board(matches), isEmpty);
    final board = _board(matches, GameMode.raceToRacks);
    expect(board['Bino']!.wins, 1);
    expect(board['Bino']!.points, 2);
    expect(board['Bino']!.playTime, const Duration(hours: 1));
    expect(board['Damy']!.games, 1);
    expect(board['Damy']!.winRate, 0);
  });

  group('screen', () {
    Future<void> open(WidgetTester tester, List<MatchModel> matches) async {
      SharedPreferences.setMockInitialValues({});
      tester.view
        ..physicalSize = const Size(844, 390)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cubit = MatchBoardCubit();
      addTearDown(cubit.close);
      await cubit.load();
      for (final match in matches) {
        await cubit.updateMatch(match);
      }
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: HistoryScreen(
              matches: cubit.state.matches,
              currentMatchId: null,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Leaderboard'));
      await tester.pumpAndSettle();
    }

    List<String> order(WidgetTester tester, List<String> names) => names
      ..sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );

    testWidgets('ranks by points, or by the column tapped', (tester) async {
      await open(tester, [
        // Bino has the most points, Damy wins more often.
        _game(['Bino', 'Damy', 'James'], [
          [9, 1, -10],
        ]),
        _game(['Bino', 'Damy', 'James'], [
          [-1, 2, -1],
        ]),
      ]);
      final names = ['James', 'Damy', 'Bino'];
      expect(order(tester, names), ['Bino', 'Damy', 'James']);
      expect(find.text('+8'), findsOneWidget);
      expect(find.text(r'-$110'), findsOneWidget);

      await tester.tap(find.text('Win rate'));
      await tester.pumpAndSettle();
      expect(order(tester, names), ['Damy', 'Bino', 'James']);
      expect(find.text('100%'), findsOneWidget);

      // Everyone played as long, so they share the first place.
      await tester.tap(find.text('Time'));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNWidgets(3));

      await tester.tap(find.text('Race'));
      await tester.pumpAndSettle();
      expect(find.text('No finished races yet'), findsOneWidget);
    });

    testWidgets('starts on races when there is nothing else', (tester) async {
      await open(tester, [
        _game(['Bino', 'Damy'], [
          [1, 0],
          [1, 0],
        ], mode: GameMode.raceToRacks),
      ]);
      expect(find.text('Racks'), findsOneWidget);
      expect(find.text('Bino'), findsOneWidget);
    });
  });
}
