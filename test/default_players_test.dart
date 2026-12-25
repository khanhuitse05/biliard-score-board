import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/default_player.dart';
import 'package:score_board/screens/default_players_screen.dart';
import 'package:score_board/screens/match_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'no_joiners.dart';

const _three = [
  DefaultPlayer('Bino', inNewGame: true),
  DefaultPlayer('Damy'),
  DefaultPlayer('James', inNewGame: true),
];

final _nameField = find.byType(TextField).first;
final _sloganField = find.byType(TextField).last;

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
    setUp(() => SharedPreferences.setMockInitialValues(noJoiners));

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

  test('slogans survive a restart, even when cleared', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = await _load();
    await cubit.setDefaultPlayers(const [
      DefaultPlayer('Khá'),
      DefaultPlayer('Tèo', slogan: 'Hehe'),
    ]);
    final players = (await _load()).state.defaultPlayers;
    expect(players.map((p) => p.slogan), ['', 'Hehe']);
  });

  test('a list saved before slogans gets the initial ones', () async {
    SharedPreferences.setMockInitialValues({
      'default_players':
          '[{"name":"Bino","inNewGame":true},{"name":"Tèo","inNewGame":false}]',
    });
    final players = (await _load()).state.defaultPlayers;
    expect(players.map((p) => p.slogan), ['Của thầy', '']);
    expect(players.first.inNewGame, isTrue);
  });

  group('edit screen', () {
    // Opens the screen the way a user does: from the edit player dialog.
    Future<MatchBoardCubit> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(noJoiners);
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

    Future<void> swipe(WidgetTester tester, String name) async {
      await tester.drag(find.text(name), const Offset(-200, 0));
      await tester.pumpAndSettle();
    }

    // In small steps, like a finger: the list follows each row it passes.
    Future<void> dragHandle(WidgetTester tester, String name, double dy) async {
      final handle = find.descendant(
        of: find.ancestor(
          of: find.text(name),
          matching: find.byType(InkWell),
        ),
        matching: find.byIcon(Icons.drag_indicator_rounded),
      );
      final drag = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(Offset(0, dy / 12));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();
    }

    List<String> joining(MatchBoardCubit cubit) => [
      for (final p in cubit.state.defaultPlayers)
        if (p.inNewGame) p.name,
    ];

    testWidgets('adds a name, which the dialog then offers', (tester) async {
      final cubit = await open(tester);
      await tester.tap(find.text('Add name'));
      await tester.pumpAndSettle();
      FilledButton save() => tester.widget(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(save().onPressed, isNull);

      await tester.enterText(_nameField, 'bino ');
      await tester.pump();
      expect(find.text('Already in the list'), findsOneWidget);
      expect(save().onPressed, isNull);

      await tester.enterText(_nameField, 'Tèo');
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bino', 'James', 'Damy', 'Tèo']);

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
      await swipe(tester, 'Bino');
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(_nameField, 'Bin');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bin', 'James', 'Damy']);
      expect(cubit.state.defaultPlayers.first.inNewGame, isTrue);
    });

    testWidgets('edits and clears a slogan', (tester) async {
      final cubit = await open(tester);
      Future<void> save(String slogan) async {
        await swipe(tester, 'Bino');
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        await tester.enterText(_sloganField, slogan);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
      }

      await save(' Của thầy ');
      expect(cubit.state.defaultPlayers.first.name, 'Bino');
      expect(cubit.state.defaultPlayers.first.slogan, 'Của thầy');
      expect(find.text('Của thầy'), findsOneWidget);
      await swipe(tester, 'Bino');
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('8/$maxSloganLength'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear slogan'));
      await tester.pump();
      expect(find.byTooltip('Clear slogan'), findsNothing);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(cubit.state.defaultPlayers.first.slogan, '');
      expect(find.text('Của thầy'), findsNothing);
    });

    testWidgets('the name popup fits above a landscape keyboard', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Add name'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 210);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final finder in [find.text('Add'), _nameField, _sloganField]) {
        expect(tester.getRect(finder).bottom, lessThanOrEqualTo(180));
      }
    });

    testWidgets('deletes, and can undo', (tester) async {
      final cubit = await open(tester);
      await swipe(tester, 'Damy');
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bino', 'James']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(_names(cubit), ['Bino', 'James', 'Damy']);
    });

    testWidgets('shows the actions of one row at a time', (tester) async {
      final cubit = await open(tester);
      expect(find.text('Delete'), findsNothing);
      await swipe(tester, 'Bino');
      await tester.longPress(find.text('Damy'));
      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsOneWidget);

      // Closes the row instead of switching the player.
      await tester.tap(find.text('Damy'));
      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsNothing);
      expect(joining(cubit), ['Bino', 'James']);
    });

    testWidgets('lists who joins first, with their seats', (tester) async {
      await open(tester);
      final tops = [
        for (final text in [
          'Joins new games',
          'Bino',
          'James',
          'Everyone else',
          'Damy',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('3'), findsNothing);
      expect(find.text('Race'), findsNWidgets(2));
    });

    testWidgets('switches who joins new games', (tester) async {
      final cubit = await open(tester);
      Future<void> toggle(int index) async {
        await tester.tap(find.byType(Switch).at(index));
        await tester.pumpAndSettle();
      }

      // Joins last, and leaves to the top of the others.
      await toggle(2);
      expect(joining(cubit), ['Bino', 'James', 'Damy']);
      expect(find.text('Everyone else'), findsNothing);
      await toggle(0);
      expect(joining(cubit), ['James', 'Damy']);
      expect(_names(cubit), ['James', 'Damy', 'Bino']);

      await toggle(0);
      await toggle(0);
      expect(joining(cubit), isEmpty);
      expect(find.text('Switch on who joins every new game'), findsOneWidget);
    });

    testWidgets('reorders by dragging the handle', (tester) async {
      final cubit = await open(tester);
      await dragHandle(tester, 'Bino', 60);
      expect(_names(cubit), ['James', 'Bino', 'Damy']);
      expect(joining(cubit), ['James', 'Bino']);
    });

    testWidgets('dragging to the other group changes who joins', (
      tester,
    ) async {
      final cubit = await open(tester);
      await dragHandle(tester, 'Damy', -180);
      expect(joining(cubit), ['Damy', 'Bino', 'James']);
      await dragHandle(tester, 'James', -60);
      expect(joining(cubit), ['Damy', 'James', 'Bino']);

      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await dragHandle(tester, 'James', 120);
      expect(joining(cubit), ['Damy']);
      expect(_names(cubit).first, 'Damy');
    });
  });
}
