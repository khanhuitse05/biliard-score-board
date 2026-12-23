import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/play_session.dart';
import 'package:score_board/models/player.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/screens/history_screen.dart';
import 'package:score_board/screens/match_details_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Noon, so that no game of a day slips into the next.
DateTime _noon(int daysAgo) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - daysAgo, 12);
}

/// A game that took 85 minutes, with the total points of each player.
MatchModel _game(
  String id,
  DateTime start,
  Map<String, int> scores, {
  GameMode mode = GameMode.zeroSum,
}) {
  final end = start.add(const Duration(minutes: 85));
  return MatchModel(
    id: id,
    createdAt: start,
    endedAt: end,
    gameMode: mode,
    players: [
      for (final name in scores.keys)
        Player(
          id: name,
          name: name,
          color: Colors.blue,
          sessions: [
            if (mode == GameMode.zeroSum) PlaySession(checkIn: start),
          ],
        ),
    ],
    rounds: [
      if (scores.values.any((score) => score != 0))
        RoundModel(
          index: 1,
          createdAt: start,
          changedAt: end,
          entries: [
            for (final MapEntry(:key, :value) in scores.entries)
              RoundEntry(playerId: key, delta: value),
          ],
        ),
    ],
  );
}

void main() {
  MatchModel? opened;

  /// Shows [matches], with the last one on the board.
  Future<void> open(
    WidgetTester tester,
    List<MatchModel> matches, {
    Size size = const Size(844, 390),
  }) async {
    opened = null;
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = MatchBoardCubit();
    addTearDown(cubit.close);
    for (final match in matches) {
      await cubit.updateMatch(match);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              opened = await Navigator.of(context).push<MatchModel>(
                MaterialPageRoute(
                  builder: (_) => BlocProvider.value(
                    value: cubit,
                    child: const HistoryScreen(),
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('games are grouped by day, latest first', (tester) async {
    await open(tester, [
      _game('old', DateTime(2020, 2, 3, 12), {'Old': 1, 'Older': -1}),
      _game('yesterday', _noon(1), {'An': 1, 'Khoa': -1}),
      _game('first', _noon(0), {'Huy': 1, 'Nam': -1}),
      _game('second', _noon(0).add(const Duration(hours: 2)), {
        'Minh': 1,
        'Linh': -1,
      }),
    ], size: const Size(844, 1000));
    final order = [
      'Today',
      'Minh',
      'Huy',
      'Yesterday',
      'An',
      'Mon 3 Feb 2020',
      'Old',
    ];
    final tops = [
      for (final text in order) tester.getTopLeft(find.text(text)).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.text('On board'), findsOneWidget);
    expect(find.text('12:00 · 1h 25m'), findsNWidgets(3));
  });

  testWidgets('scores go from high to low, with a sign in Đánh Đền', (
    tester,
  ) async {
    await open(tester, [
      _game('game', _noon(0), {'Huy': -6, 'Minh': 14, 'Linh': -8}),
    ]);
    expect(find.text('+14'), findsOneWidget);
    final lefts = [
      for (final name in ['Minh', 'Huy', 'Linh'])
        tester.getTopLeft(find.text(name)).dx,
    ];
    expect(lefts, [...lefts]..sort());
  });

  testWidgets('the filter shows one mode', (tester) async {
    await open(tester, [
      _game('game', _noon(0), {'Huy': 1, 'Nam': -1}),
    ]);
    await tester.tap(find.text('Race'));
    await tester.pumpAndSettle();
    expect(find.text('Huy'), findsNothing);
    expect(find.text('No races yet'), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Huy'), findsOneWidget);
  });

  testWidgets('games without scores are left out', (tester) async {
    await open(tester, [
      _game('even', _noon(1), {'Huy': 1, 'Nam': -1}).copyWith(
        rounds: [
          for (final (i, delta) in [1, -1].indexed)
            RoundModel(
              index: i + 1,
              createdAt: _noon(1),
              entries: [
                RoundEntry(playerId: 'Huy', delta: delta),
                RoundEntry(playerId: 'Nam', delta: -delta),
              ],
            ),
        ],
      ),
      _game('taken back', _noon(0), {'Minh': 1, 'Linh': -1}).copyWith(
        rounds: [
          RoundModel(
            index: 1,
            createdAt: _noon(0),
            changedAt: _noon(0),
            entries: [RoundEntry(playerId: 'Minh', delta: 0)],
          ),
        ],
      ),
      _game('board', _noon(0), {'An': 0, 'Khoa': 0}),
    ]);
    // Played, although everyone ended up at 0.
    expect(find.text('Huy'), findsOneWidget);
    expect(find.text('Minh'), findsNothing);
    expect(find.text('An'), findsNothing);
  });

  testWidgets('a race shows racks, and opens on the board', (tester) async {
    await open(tester, [
      _game('race', _noon(0), {
        'Linh': 5,
        'Minh': 7,
      }, mode: GameMode.raceToRacks),
    ]);
    expect(find.text('Race to 7'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.byTooltip('Game details'), findsNothing);
    await tester.tap(find.text('Race to 7'));
    await tester.pumpAndSettle();
    expect(opened?.id, 'race');
  });

  testWidgets('details open without leaving history', (tester) async {
    await open(tester, [
      _game('game', _noon(0), {'Huy': 1, 'Nam': -1}),
    ]);
    await tester.tap(find.byTooltip('Game details'));
    await tester.pumpAndSettle();
    expect(find.byType(MatchDetailsScreen), findsOneWidget);
    expect(opened, isNull);
  });

  testWidgets('four players that do not fit in a row take two each', (
    tester,
  ) async {
    await open(tester, [
      _game('game', _noon(0), {'Minh': 6, 'Linh': -1, 'Huy': -2, 'Nam': -3}),
    ], size: const Size(568, 320));
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Linh'), top('Minh'));
    expect(top('Huy'), greaterThan(top('Linh')));
    expect(top('Nam'), top('Huy'));
  });

  testWidgets('many players and long names fit a small screen', (tester) async {
    await open(tester, [
      _game('small', _noon(1), {'Huy': 1, 'Nam': -1}),
      _game('big', _noon(0), {
        'A very long name that never ends': 8,
        for (var i = 1; i <= 8; i++) 'Guest $i': -1,
      }),
    ], size: const Size(568, 320));
    // Wraps instead of squeezing everyone into one row.
    expect(
      tester.getTopLeft(find.text('Guest 8')).dy,
      greaterThan(tester.getTopLeft(find.text('Guest 1')).dy),
    );
    await tester.scrollUntilVisible(find.text('Huy'), 100);
    expect(tester.takeException(), isNull);
  });
}
