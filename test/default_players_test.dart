import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/default_player.dart';
import 'package:score_board/screens/default_players_screen.dart';
import 'package:score_board/screens/match_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _three = [
  DefaultPlayer('Bino', inNewGame: true),
  DefaultPlayer('Damy'),
  DefaultPlayer('James', inNewGame: true),
];

Future<MatchBoardCubit> _load() async {
  final cubit = MatchBoardCubit();
  addTearDown(cubit.close);
  await cubit.load();
  return cubit;
}

List<String> _names(MatchBoardCubit cubit) =>
    cubit.state.defaultPlayers.map((p) => p.name).toList();

List<String> _playing(MatchBoardCubit cubit) =>
    cubit.state.currentMatch!.players.map((p) => p.name).toList();

void main() {
  group('new games', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('start with the ticked players, in order', () async {
      final cubit = await _load();
      await cubit.setDefaultPlayers([
        ..._three,
        const DefaultPlayer('Nát', inNewGame: true),
      ]);
      await cubit.newMatch();
      expect(_playing(cubit), ['Bino', 'James', 'Nát']);
      final players = cubit.state.currentMatch!.players;
      expect(players.map((p) => p.id).toSet(), hasLength(3));
      expect(players.map((p) => p.color).toSet(), hasLength(3));
      expect(players.every((p) => p.sessions.single.isOpen), isTrue);

      await cubit.newRaceMatch();
      expect(_playing(cubit), ['Bino', 'James']);
    });

    test('are topped up to two players', () async {
      final cubit = await _load();
      await cubit.newMatch();
      expect(_playing(cubit), ['Player 1', 'Player 2']);

      await cubit.setDefaultPlayers(_three.take(2).toList());
      await cubit.newMatch();
      expect(_playing(cubit), ['Bino', 'Player 2']);
      await cubit.newRaceMatch();
      expect(_playing(cubit), ['Bino', 'Player 2']);
    });
  });

  test('the list survives a restart, even when empty', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = await _load();
    expect(cubit.state.defaultPlayers, initialDefaultPlayers);
    await cubit.setDefaultPlayers(_three);
    final reloaded = await _load();
    expect(_names(reloaded), ['Bino', 'Damy', 'James']);
    expect(reloaded.state.defaultPlayers.map((p) => p.inNewGame), [
      true,
      false,
      true,
    ]);
    await reloaded.setDefaultPlayers([]);
    expect((await _load()).state.defaultPlayers, isEmpty);
  });

  test('a damaged list falls back to the initial names', () async {
    SharedPreferences.setMockInitialValues({'default_players': '[{'});
    final cubit = await _load();
    expect(cubit.state.loading, isFalse);
    expect(cubit.state.defaultPlayers, initialDefaultPlayers);
  });

  group('edit screen', () {
    // Opens the screen the way a user does: from the edit player dialog.
    Future<MatchBoardCubit> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view
        ..physicalSize = const Size(844, 390)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cubit = await _load();
      await cubit.setDefaultPlayers(_three);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: MatchScreen(onOpenHistory: () {}),
          ),
        ),
      );
      await tester.longPress(find.text('Player 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit default names'));
      await tester.pumpAndSettle();
      expect(find.byType(DefaultPlayersScreen), findsOneWidget);
      return cubit;
    }

    testWidgets('adds a name, which the dialog then offers', (tester) async {
      final cubit = await open(tester);
      await tester.tap(find.text('Add name'));
      await tester.pumpAndSettle();
      FilledButton save() => tester.widget(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(save().onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'bino ');
      await tester.pump();
      expect(find.text('Already in the list'), findsOneWidget);
      expect(save().onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'Tèo');
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bino', 'Damy', 'James', 'Tèo']);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, 'Tèo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(_playing(cubit), ['Tèo', 'Player 2']);
    });

    testWidgets('renames, and keeps the tick', (tester) async {
      final cubit = await open(tester);
      await tester.tap(find.byTooltip('Edit Bino'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Bin');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bin', 'Damy', 'James']);
      expect(cubit.state.defaultPlayers.first.inNewGame, isTrue);
    });

    testWidgets('deletes, and can undo', (tester) async {
      final cubit = await open(tester);
      await tester.tap(find.byTooltip('Delete Damy'));
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bino', 'James']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bino', 'Damy', 'James']);
    });

    testWidgets('ticks who joins new games', (tester) async {
      final cubit = await open(tester);
      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).at(0));
      await tester.pumpAndSettle();
      expect(cubit.state.defaultPlayers.map((p) => p.inNewGame), [
        false,
        true,
        true,
      ]);
    });

    testWidgets('reorders by dragging the handle', (tester) async {
      final cubit = await open(tester);
      // In small steps, like a finger: the list follows each row it passes.
      Future<void> dragHandle(int index, double dy) async {
        final handle = find.byIcon(Icons.drag_handle_rounded).at(index);
        final drag = await tester.startGesture(tester.getCenter(handle));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 12; i++) {
          await drag.moveBy(Offset(0, dy / 12));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await drag.up();
        await tester.pumpAndSettle();
      }

      final row = tester.getSize(find.byType(ListTile).first).height;
      await dragHandle(0, row * 2);
      expect(_names(cubit), ['Damy', 'James', 'Bino']);
      await dragHandle(1, -row);
      expect(_names(cubit), ['James', 'Damy', 'Bino']);
    });
  });
}
