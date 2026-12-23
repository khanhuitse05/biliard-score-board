import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/screens/match_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Racks for the first player, followed by those for the second.
List<RoundModel> _racks(int first, int second) => [
  for (var i = 0; i < first + second; i++)
    RoundModel(
      index: i + 1,
      entries: [RoundEntry(playerId: i < first ? 'p1' : 'p2', delta: 1)],
      createdAt: DateTime(2026, 1, 1, 20, i),
    ),
];

String? _winner(int first, int second, {required int target}) =>
    MatchModel.createRaceDefault(
      raceTarget: target,
    ).copyWith(rounds: _racks(first, second)).raceWinner?.id;

void main() {
  test('nobody wins a race before the target', () {
    expect(_winner(0, 0, target: 7), null);
    expect(_winner(6, 6, target: 7), null);
  });

  test('the first to the target wins', () {
    expect(_winner(7, 6, target: 7), 'p1');
    expect(_winner(6, 7, target: 7), 'p2');
  });

  test('with both past a lowered target, the leader wins', () {
    expect(_winner(5, 6, target: 5), 'p2');
    expect(_winner(6, 5, target: 5), 'p1');
    expect(_winner(6, 6, target: 5), null);
  });

  testWidgets('a level race past a lowered target goes to the next rack', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(844, 390)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = MatchBoardCubit();
    await cubit.load();
    addTearDown(cubit.close);
    await cubit.newRaceMatch();
    await cubit.updateMatch(
      cubit.state.currentMatch!.copyWith(rounds: _racks(6, 6)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: MatchScreen(onOpenHistory: () {}),
        ),
      ),
    );

    await tester.tap(find.text('Race to 7'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(cubit.state.currentMatch!.raceTarget, 5);
    expect(cubit.state.currentMatch!.endedAt, null);
    expect(find.text('VICTORY'), findsNothing);

    await tester.tapAt(const Offset(700, 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(cubit.state.currentMatch!.raceWinner!.id, 'p2');
    expect(cubit.state.currentMatch!.endedAt, isNotNull);
    expect(find.text('VICTORY'), findsOneWidget);
  });

  testWidgets('taps on both sides in one frame both count', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(844, 390)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = MatchBoardCubit();
    await cubit.load();
    addTearDown(cubit.close);
    await cubit.newRaceMatch();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: MatchScreen(onOpenHistory: () {}),
        ),
      ),
    );

    await tester.tapAt(const Offset(150, 200));
    await tester.tapAt(const Offset(700, 200));
    await tester.pump();
    final match = cubit.state.currentMatch!;
    expect(match.scoreFor('p1'), 1);
    expect(match.scoreFor('p2'), 1);
    expect([for (final r in match.rounds) r.index], [1, 2]);
    await tester.pumpWidget(const SizedBox());
  });
}
