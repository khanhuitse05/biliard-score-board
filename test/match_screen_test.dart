import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/color.dart';
import 'package:score_board/models/default_player.dart';
import 'package:score_board/models/play_session.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/screens/leaderboard_screen.dart';
import 'package:score_board/screens/match_details_screen.dart';
import 'package:score_board/screens/match_screen.dart';
import 'package:score_board/widgets/balance_pill.dart';
import 'package:score_board/widgets/lock_button.dart';
import 'package:score_board/widgets/new_game_dialog.dart';
import 'package:score_board/widgets/options_panel.dart';
import 'package:score_board/widgets/player_column.dart';
import 'package:score_board/widgets/player_dialog.dart';
import 'package:score_board/widgets/round_history_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'no_joiners.dart';

const _notch = EdgeInsets.fromLTRB(59, 0, 59, 21);
const _screen = Size(844, 390);

Future<MatchBoardCubit> _pumpBoard(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(noJoiners);
  tester.view
    ..physicalSize = _screen
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(left: 59, right: 59, bottom: 21);
  addTearDown(tester.view.reset);

  final cubit = MatchBoardCubit();
  await cubit.load();
  addTearDown(cubit.close);
  await tester.pumpWidget(
    MaterialApp(
      home: BlocProvider.value(
        value: cubit,
        child: MatchScreen(onOpenHistory: () {}),
      ),
    ),
  );
  return cubit;
}

Finder _tile(int i) => find.byType(PlayerColumn).at(i);

PlayerColumn _tileWidget(WidgetTester tester, int i) =>
    tester.widget<PlayerColumn>(_tile(i));

// Pumps by hand, since a running countdown would let pumpAndSettle end the
// round.
Future<void> _pumpSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Adds a player, or one with the suggested name when [name] is null.
Future<void> _addPlayer(WidgetTester tester, String? name) async {
  await tester.tap(find.byIcon(Icons.more_vert));
  await _pumpSheet(tester);
  await tester.tap(find.text('Add player'));
  await _pumpSheet(tester);
  final button = name == null
      ? find.widgetWithText(FilledButton, 'Add')
      : find.text(name);
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await _pumpSheet(tester);
}

Future<void> _removePlayer(WidgetTester tester, int i) async {
  await tester.longPress(_tile(i));
  await _pumpSheet(tester);
  await tester.ensureVisible(find.text('Remove'));
  await tester.pump();
  await tester.tap(find.text('Remove'));
  await _pumpSheet(tester);
}

Future<void> _finishTimers(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  testWidgets('names and scores stay inside the safe area', (tester) async {
    await _pumpBoard(tester);
    final safe = _notch.deflateRect(Offset.zero & _screen);

    for (final text in ['Player 1', 'Player 2']) {
      final rect = tester.getRect(find.text(text));
      expect(safe.contains(rect.topLeft), isTrue, reason: '$text $rect');
      expect(rect.bottom, lessThanOrEqualTo(safe.bottom));
    }
    for (final score in find.text('0').evaluate()) {
      final box = score.renderObject! as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      expect(rect.left, greaterThanOrEqualTo(safe.left));
      expect(rect.right, lessThanOrEqualTo(safe.right));
    }
    // The colored background still reaches the edges.
    expect(tester.getRect(_tile(0)).left, 0);
    expect(tester.getRect(_tile(1)).right, _screen.width);
    await _finishTimers(tester);
  });

  testWidgets('a balanced round shows a text and cheers the top scorer', (
    tester,
  ) async {
    await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await tester.pump();
    expect(find.text('DIFF: +1'), findsOneWidget);

    await tester.tap(_tile(1), buttons: 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('DIFF'), findsNothing);
    expect(_tileWidget(tester, 0).cheering, isFalse);

    await tester.pump(const Duration(milliseconds: 500));
    expect(_tileWidget(tester, 0).cheering, isTrue);
    expect(_tileWidget(tester, 1).cheering, isFalse);

    // Any further change ends the celebration.
    await tester.tap(_tile(0));
    await tester.pump();
    expect(_tileWidget(tester, 0).cheering, isFalse);
    await _finishTimers(tester);
  });

  testWidgets('a balanced round shows its winner with their slogan', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);
    await cubit.setDefaultPlayers(const [
      DefaultPlayer('player 1', slogan: 'Slogan one'),
      DefaultPlayer('Player 2'),
    ]);
    final lock = tester.getRect(find.byType(LockButton));
    Finder inPill(Finder finder) =>
        find.descendant(of: find.byType(BalancePill), matching: finder);

    await tester.tap(_tile(0));
    await tester.tap(_tile(1), buttons: 2);
    await tester.pump();
    // The scores may still be changing, so it is too early to celebrate.
    await tester.pump(const Duration(milliseconds: 300));
    expect(inPill(find.byType(Text)), findsNothing);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 700));
    expect(inPill(find.text('Slogan one')), findsOneWidget);
    expect(inPill(find.text('Player 1 +1')), findsOneWidget);
    expect(tester.getRect(find.byType(LockButton)), lock);

    // Player 2 wins now, and has no slogan.
    for (var i = 0; i < 2; i++) {
      await tester.tap(_tile(0), buttons: 2);
      await tester.tap(_tile(1));
    }
    await tester.pump();
    expect(find.text('Slogan one'), findsNothing);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 700));
    expect(inPill(find.text('Player 2 +1')), findsOneWidget);
    expect(
      inPill(
        find.byWidgetPredicate(
          (w) => w is Text && balancedTexts.contains(w.data),
        ),
      ),
      findsOneWidget,
    );
    await _finishTimers(tester);
  });

  testWidgets('the winner still shows after a restart or a resume', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await tester.tap(_tile(1), buttons: 2);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());

    final reopened = MatchBoardCubit();
    addTearDown(reopened.close);
    await reopened.load();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: reopened,
          child: MatchScreen(onOpenHistory: () {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Player 1 +1'), findsOneWidget);
    expect(_tileWidget(tester, 0).cheering, isTrue);

    final id = cubit.state.currentMatch!.id;
    await reopened.editMatch(id, (m) => m.ended(DateTime.now()));
    await tester.pump();
    expect(find.text('Player 1 +1'), findsNothing);
    await reopened.editMatch(id, (m) => m.resumed(DateTime.now()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Player 1 +1'), findsOneWidget);
    await _finishTimers(tester);
  });

  // The last is a phone on its side, where the badge stays in the top bar.
  for (final size in const [
    Size(320, 640),
    Size(375, 667),
    Size(540, 900),
    Size(568, 320),
  ]) {
    testWidgets('tied winners share a readable badge at $size', (tester) async {
      final cubit = await _pumpBoard(tester);
      tester.view
        ..physicalSize = size
        ..padding = FakeViewPadding.zero;
      const longName = 'WWWWWWWWWWWWWWWW';
      await cubit.setDefaultPlayers([
        DefaultPlayer(longName, slogan: 'W' * 12, inNewGame: true),
        const DefaultPlayer('Bino', inNewGame: true),
        const DefaultPlayer('Damy', inNewGame: true),
      ]);
      await cubit.newMatch();
      await tester.pump();

      Future<void> celebrate() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 700));
        expect(tester.takeException(), isNull);
        final slogan = tester.getRect(find.text('W' * 12));
        expect(slogan.left, greaterThanOrEqualTo(0));
        expect(slogan.right, lessThanOrEqualTo(size.width));
      }

      await tester.tap(_tile(0));
      await tester.tap(_tile(1));
      await tester.tap(_tile(2), buttons: 2);
      await tester.tap(_tile(2), buttons: 2);
      await celebrate();
      final height = tester.getRect(find.text('W' * 12)).height;
      expect(find.text('$longName & Bino +1'), findsOneWidget);

      // A longer line of names does not make the slogan any smaller.
      await cubit.editMatch(
        cubit.state.currentMatch!.id,
        (m) => m.copyWith(
          players: [
            for (final p in m.players)
              p.name == 'Bino' ? p.copyWith(name: 'M' * 16) : p,
          ],
        ),
      );
      await tester.pump();
      expect(tester.getRect(find.text('W' * 12)).height, height);
      await _finishTimers(tester);
    });
  }

  testWidgets('three tied winners are counted, not all named', (tester) async {
    final cubit = await _pumpBoard(tester);
    await cubit.setDefaultPlayers([
      for (final name in ['Bino', 'Damy', 'James', 'Nát'])
        DefaultPlayer(name, inNewGame: true),
    ]);
    await cubit.newMatch();
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.tap(_tile(i));
      await tester.tap(_tile(3), buttons: 2);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Bino & 2 others +1'), findsOneWidget);
    await _finishTimers(tester);
  });

  test('no random text is listed twice', () {
    expect(balancedTexts.toSet(), hasLength(balancedTexts.length));
  });

  testWidgets('taps in quick succession all count', (tester) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await tester.tap(_tile(0));
    await tester.tap(_tile(1), buttons: 2);
    expect(cubit.state.currentMatch!.scoreFor('p1'), 2);
    expect(cubit.state.currentMatch!.scoreFor('p2'), -1);
    await _finishTimers(tester);
  });

  testWidgets('a checked out player keeps their score until back in', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);

    await tester.longPress(_tile(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check out'));
    await tester.pumpAndSettle();
    expect(find.text('OUT'), findsOneWidget);

    await tester.tap(_tile(0));
    await tester.pump();
    expect(cubit.state.currentMatch!.scoreFor('p1'), 0);
    expect(find.textContaining('is out'), findsOneWidget);

    await tester.longPress(_tile(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check in'));
    await tester.pumpAndSettle();
    expect(find.text('OUT'), findsNothing);

    await tester.tap(_tile(0));
    await tester.pump();
    expect(cubit.state.currentMatch!.scoreFor('p1'), 1);

    // Leaving now would freeze a score the open round may need to correct.
    await tester.longPress(_tile(0));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Balance this round first'), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('game details open from the options', (tester) async {
    await _pumpBoard(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Game details'));
    await tester.pumpAndSettle();
    expect(find.byType(MatchDetailsScreen), findsOneWidget);
    expect(find.text('Result'), findsOneWidget);
    expect(find.text('Score over time'), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('all options fit beside the notch without scrolling', (
    tester,
  ) async {
    await _pumpBoard(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    for (final label in [
      'Add player',
      'Game details',
      'Reset match',
      'New game',
      'History',
      'Leaderboard',
    ]) {
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThan(_notch.left), reason: label);
      expect(
        rect.bottom,
        lessThan(_screen.height - _notch.bottom),
        reason: label,
      );
    }
    // Beside the panel is the board, and tapping it closes the panel.
    await tester.tapAt(const Offset(700, 200));
    await tester.pumpAndSettle();
    expect(find.byType(OptionsPanel), findsNothing);
    await _finishTimers(tester);
  });

  testWidgets('a fling to the left closes the options', (tester) async {
    await _pumpBoard(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.fling(find.text('This game'), const Offset(-150, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(OptionsPanel), findsNothing);
    await _finishTimers(tester);
  });

  testWidgets('a race only offers what applies to it', (tester) async {
    final cubit = await _pumpBoard(tester);
    await cubit.newRaceMatch();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Add player'), findsNothing);
    expect(find.text('Game details'), findsNothing);
    expect(find.text('Reset match'), findsOneWidget);
    await tester.tap(find.text('Leaderboard'));
    await tester.pumpAndSettle();
    expect(find.byType(LeaderboardScreen), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('a race player can only be renamed', (tester) async {
    final cubit = await _pumpBoard(tester);
    await cubit.newRaceMatch();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Player 2'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerDialog), findsOneWidget);
    expect(find.text('Check out'), findsNothing);
    expect(find.text('Remove'), findsNothing);
    await tester.tap(find.text('Bino'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(cubit.state.currentMatch!.players.last.name, 'Bino');
    await _finishTimers(tester);
  });

  testWidgets('a player added during a game is checked in', (tester) async {
    final cubit = await _pumpBoard(tester);
    final before = DateTime.now();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add player'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bino'));
    await tester.pumpAndSettle();

    final added = cubit.state.currentMatch!.players.last;
    expect(added.name, 'Bino');
    expect(added.sessions.single.isOpen, isTrue);
    expect(added.sessions.single.checkIn.isBefore(before), isFalse);

    // Their sheet shows when they came in, and lets them check out.
    await tester.longPress(_tile(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check out'));
    await tester.pumpAndSettle();
    expect(cubit.state.currentMatch!.players.last.isCheckedOut, isTrue);
    await _finishTimers(tester);
  });

  group('a round that ends while the player sheet is open stays ended', () {
    // Balances round 1, opens a sheet, then lets the countdown start round 2.
    Future<MatchBoardCubit> openSheetAndAdvance(
      WidgetTester tester,
      Future<void> Function() openSheet,
    ) async {
      final cubit = await _pumpBoard(tester);
      await tester.tap(_tile(0));
      await tester.tap(_tile(1), buttons: 2);
      await tester.pump();
      await openSheet();
      expect(cubit.state.currentMatch!.rounds, hasLength(1));
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(cubit.state.currentMatch!.rounds, hasLength(2));
      return cubit;
    }

    Future<void> openEditSheet(WidgetTester tester) async {
      await tester.longPress(_tile(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    void expectRoundKept(MatchBoardCubit cubit) {
      final match = cubit.state.currentMatch!;
      expect(match.rounds.map((r) => r.index), [1, 2]);
      expect(match.rounds.last.entries, isEmpty);
      expect(match.scoreFor('p1'), 1);
    }

    testWidgets('when renaming', (tester) async {
      final cubit = await openSheetAndAdvance(
        tester,
        () => openEditSheet(tester),
      );
      await tester.tap(find.text('Bino'));
      await tester.pump();
      // Nothing changes until it is saved.
      expect(cubit.state.currentMatch!.players.last.name, 'Player 2');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expectRoundKept(cubit);
      expect(cubit.state.currentMatch!.players.map((p) => p.name), [
        'Player 1',
        'Bino',
      ]);
      await _finishTimers(tester);
    });

    testWidgets('when adding', (tester) async {
      final cubit = await openSheetAndAdvance(tester, () async {
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Add player'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      });
      await tester.tap(find.text('Bino'));
      await tester.pump();
      expectRoundKept(cubit);
      expect(cubit.state.currentMatch!.players.map((p) => p.name), [
        'Player 1',
        'Player 2',
        'Bino',
      ]);
      await _finishTimers(tester);
    });

    testWidgets('when removing', (tester) async {
      final cubit = await openSheetAndAdvance(tester, () async {
        await _addPlayer(tester, 'Bino');
        await tester.longPress(_tile(2));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      });
      await tester.ensureVisible(find.text('Remove'));
      await tester.pump();
      await tester.tap(find.text('Remove'));
      await tester.pump();
      expectRoundKept(cubit);
      expect(cubit.state.currentMatch!.players.map((p) => p.id), ['p1', 'p2']);
      await _finishTimers(tester);
    });
  });

  testWidgets('another game opens unlocked', (tester) async {
    final cubit = await _pumpBoard(tester);
    bool isLocked() =>
        tester.widget<LockButton>(find.byType(LockButton)).isLocked;
    await tester.tap(find.byType(LockButton));
    await tester.pump();
    expect(isLocked(), isTrue);

    // Changes to the same game leave the lock alone.
    final first = cubit.state.currentMatch!;
    await cubit.editMatch(first.id, (m) => m.copyWith(tableFee: 100));
    await tester.pump();
    expect(isLocked(), isTrue);

    await cubit.newMatch();
    await tester.pump();
    expect(isLocked(), isFalse);
    await _finishTimers(tester);
  });

  testWidgets('players never share a color while one is free', (tester) async {
    final cubit = await _pumpBoard(tester);
    List<int> colors() => [
      for (final p in cubit.state.currentMatch!.players) p.color.toARGB32(),
    ];
    await _addPlayer(tester, 'Bino');
    await _removePlayer(tester, 0);
    await _addPlayer(tester, 'Damy');
    expect(colors().toSet(), hasLength(3));

    // As many players as there are colors can play at once.
    final count = kPlayerColors.length;
    await cubit.setDefaultPlayers([
      for (var i = 0; i < count; i++) DefaultPlayer('P$i', inNewGame: true),
    ]);
    await cubit.newMatch();
    expect(colors().toSet(), hasLength(count));
    expect(
      cubit.state.currentMatch!.players
          .map((p) => playerChartColor(p.color))
          .toSet(),
      hasLength(count),
    );
    await _finishTimers(tester);
  });

  testWidgets('a cleared name keeps the old one', (tester) async {
    final cubit = await _pumpBoard(tester);
    await tester.longPress(_tile(0));
    await _pumpSheet(tester);
    await tester.enterText(find.byType(TextField), ' ');
    await tester.ensureVisible(find.text('Save'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await _pumpSheet(tester);
    expect(cubit.state.currentMatch!.players.first.name, 'Player 1');
    await _finishTimers(tester);
  });

  testWidgets('players added without a name get a free number', (tester) async {
    final cubit = await _pumpBoard(tester);
    await _addPlayer(tester, null);
    await _removePlayer(tester, 0);
    await _addPlayer(tester, null);
    expect(cubit.state.currentMatch!.players.map((p) => p.name), [
      'Player 2',
      'Player 3',
      'Player 4',
    ]);
    await _finishTimers(tester);
  });

  testWidgets('a player with points cannot be removed', (tester) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await tester.tap(_tile(1), buttons: 2);
    await tester.pump();
    expect(cubit.state.currentMatch!.scoreFor('p2'), isNot(0));
    await tester.longPress(_tile(1));
    await _pumpSheet(tester);
    expect(find.text('Check out'), findsOneWidget);
    expect(find.text('Remove'), findsNothing);
    await _finishTimers(tester);
  });

  testWidgets('everything about a player fits, also above the keyboard', (
    tester,
  ) async {
    await _pumpBoard(tester);
    await tester.longPress(_tile(0));
    await _pumpSheet(tester);
    final card = find.byType(PlayerDialog);
    expect(find.descendant(of: card, matching: find.text('0')), findsOneWidget);
    for (final label in ['Check out', 'Bino', 'Edit default names', 'Remove']) {
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
    }

    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.tap(find.byType(TextField));
    await _pumpSheet(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Save').hitTestable(), findsOneWidget);
    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThan(_screen.height - 200),
    );
    await _finishTimers(tester);
  });

  testWidgets('an ended game offers no reset', (tester) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Reset match'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await cubit.editMatch(
      cubit.state.currentMatch!.id,
      (m) => m.ended(DateTime.now()),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Reset match'), findsNothing);
    await _finishTimers(tester);
  });

  testWidgets('resetting a race asks first', (tester) async {
    final cubit = await _pumpBoard(tester);
    await cubit.newRaceMatch();
    final race = cubit.state.currentMatch!;
    await cubit.updateMatch(
      race.copyWith(
        rounds: [
          RoundModel(
            index: 1,
            entries: [RoundEntry(playerId: 'p1', delta: 1)],
            createdAt: DateTime.now(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    Future<void> resetAndAnswer(String answer) async {
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset match'));
      await tester.pumpAndSettle();
      expect(cubit.state.currentMatch!.rounds, hasLength(1));
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }

    await resetAndAnswer('Cancel');
    expect(cubit.state.currentMatch!.rounds, hasLength(1));
    await resetAndAnswer('Reset');
    expect(cubit.state.currentMatch!.rounds, isEmpty);
    await _finishTimers(tester);
  });

  testWidgets('game details open from the round history', (tester) async {
    await _pumpBoard(tester);
    // Round history needs a saved round to list.
    await tester.tap(_tile(0));
    await tester.pump();
    await tester.tap(find.text('LOG 1'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Details'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MatchDetailsScreen), findsOneWidget);
    expect(find.byType(RoundHistorySheet), findsNothing);
    await _finishTimers(tester);
  });

  Future<void> openDetails(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Game details'));
    await tester.pumpAndSettle();
  }

  testWidgets('an ended game has its details beside the lock', (tester) async {
    final cubit = await _pumpBoard(tester);
    final details = find.byIcon(Icons.insights_rounded);
    expect(details, findsNothing);

    final id = cubit.state.currentMatch!.id;
    await cubit.editMatch(id, (m) => m.ended(DateTime.now()));
    await tester.pump();
    final gap =
        tester.getRect(find.byType(LockButton)).left -
        tester.getRect(details).right;
    expect(gap, inInclusiveRange(0, 20));
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.byType(MatchDetailsScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await cubit.editMatch(id, (m) => m.resumed(DateTime.now()));
    await tester.pump();
    expect(details, findsNothing);
    await _finishTimers(tester);
  });

  testWidgets('ending a game stops scoring until it is resumed', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);
    await openDetails(tester);

    await tester.tap(find.text('End game'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(cubit.state.currentMatch!.endedAt, isNull);

    await tester.tap(find.text('End game'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'End game'));
    await tester.pumpAndSettle();
    final endedAt = cubit.state.currentMatch!.endedAt;
    expect(endedAt, isNotNull);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(_tile(0));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Game ended.'), findsOneWidget);
    expect(cubit.state.currentMatch!.rounds, isEmpty);
    expect(cubit.state.currentMatch!.endedAt, endedAt);
    await tester.pumpAndSettle(const Duration(seconds: 4));

    // Undone right away, so there is nothing to ask.
    await openDetails(tester);
    await tester.tap(find.text('Resume game'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(cubit.state.currentMatch!.endedAt, isNull);
    expect(find.text('End game'), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('an unbalanced round blocks ending and starting a game', (
    tester,
  ) async {
    // Pumped by hand, since the board keeps flashing while unbalanced.
    Future<void> openOption(String label) async {
      await tester.tap(find.byIcon(Icons.more_vert));
      await _pumpSheet(tester);
      await tester.tap(find.text(label));
      await _pumpSheet(tester);
    }

    const warning = 'Scores are off by +1. Balance this round first.';
    final cubit = await _pumpBoard(tester);
    final id = cubit.state.currentMatch!.id;
    await tester.tap(_tile(0));
    await tester.pump();

    await openOption('New game');
    expect(find.text(warning), findsOneWidget);
    expect(find.byType(NewGameDialog), findsNothing);
    expect(cubit.state.currentMatch!.id, id);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(warning), findsNothing);

    await openOption('Game details');
    await tester.tap(find.text('End game'));
    await _pumpSheet(tester);
    expect(find.text(warning), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(cubit.state.currentMatch!.endedAt, isNull);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));

    // Balanced again, so both work.
    await cubit.editMatch(
      id,
      (m) => m.copyWith(
        rounds: [
          RoundModel(
            index: 1,
            createdAt: m.createdAt,
            entries: [
              RoundEntry(playerId: 'p1', delta: 1),
              RoundEntry(playerId: 'p2', delta: -1),
            ],
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.tap(find.text('End game'));
    await _pumpSheet(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _pumpSheet(tester);
    await tester.pageBack();
    await _pumpSheet(tester);
    await openOption('New game');
    expect(find.byType(NewGameDialog), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('a new game ends the last one at its last score', (tester) async {
    final cubit = await _pumpBoard(tester);
    final before = DateTime.now();
    await tester.tap(_tile(0));
    await tester.pump();
    final after = DateTime.now();
    final played = cubit.state.currentMatch!;
    expect(played.lastScoredAt!.isBefore(before), isFalse);
    expect(played.lastScoredAt!.isAfter(after), isFalse);

    // As if that was two hours ago, and nobody ended the game.
    DateTime earlier(DateTime time) => time.subtract(const Duration(hours: 2));
    await cubit.updateMatch(
      played.copyWith(
        createdAt: earlier(played.createdAt),
        players: [
          for (final p in played.players)
            p.copyWith(
              sessions: [PlaySession(checkIn: earlier(played.createdAt))],
            ),
        ],
        rounds: [
          RoundModel(
            index: 1,
            entries: played.rounds.single.entries,
            createdAt: earlier(played.createdAt),
            changedAt: earlier(played.lastScoredAt!),
          ),
        ],
      ),
    );
    await cubit.newMatch();
    final old = cubit.state.matches.firstWhere((m) => m.id == played.id);
    expect(old.endedAt, earlier(played.lastScoredAt!));
    await _finishTimers(tester);
  });

  for (final (answer, minutes) in [
    ('Yes, count it', 120),
    ('No, it was a break', 90),
  ]) {
    testWidgets('resuming later asks about the gap: $answer', (tester) async {
      final cubit = await _pumpBoard(tester);
      final now = DateTime.now();
      final started = now.subtract(const Duration(minutes: 120));
      final match = cubit.state.currentMatch!;
      await cubit.updateMatch(
        match.copyWith(
          createdAt: started,
          endedAt: now.subtract(const Duration(minutes: 30)),
          players: [
            for (final p in match.players)
              p.copyWith(sessions: [PlaySession(checkIn: started)]),
          ],
          rounds: [
            RoundModel(
              index: 1,
              entries: [],
              createdAt: started,
              changedAt: now.subtract(const Duration(minutes: 30)),
            ),
          ],
        ),
      );
      await tester.pump();
      await openDetails(tester);
      await tester.tap(find.text('Resume game'));
      await tester.pumpAndSettle();
      expect(find.textContaining('last score was 30m ago'), findsOneWidget);
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      final resumed = cubit.state.currentMatch!;
      expect(resumed.endedAt, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(_tile(0));
      await tester.pump();
      expect(cubit.state.currentMatch!.duration.inMinutes, minutes);
      await _finishTimers(tester);
    });
  }

  /// Moves every time in the game on the board back by [ago], and reopens the
  /// app.
  Future<void> returnAfter(MatchBoardCubit cubit, Duration ago) async {
    final match = cubit.state.currentMatch!;
    await cubit.updateMatch(
      match.copyWith(
        createdAt: match.createdAt.subtract(ago),
        players: [
          for (final p in match.players)
            p.copyWith(
              sessions: [PlaySession(checkIn: match.createdAt.subtract(ago))],
            ),
        ],
        rounds: [
          for (final r in match.rounds)
            RoundModel(
              index: r.index,
              entries: r.entries,
              createdAt: r.createdAt.subtract(ago),
              changedAt: r.changedAt?.subtract(ago),
            ),
        ],
      ),
    );
    await cubit.endIdleGame();
  }

  testWidgets('undoing an end asks nothing, however old the last score is', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await tester.tap(_tile(1), buttons: 2);
    // Long enough for the round to be confirmed.
    await tester.pump();
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await returnAfter(cubit, const Duration(minutes: 8));
    await tester.pump();
    await openDetails(tester);
    await tester.tap(find.text('End game'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'End game'));
    await tester.pumpAndSettle();
    final ended = cubit.state.currentMatch!;
    expect(ended.endedAt, isNotNull);
    expect(ended.effectiveEndTime, ended.lastScoredAt);

    await tester.tap(find.text('Resume game'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(cubit.state.currentMatch!.endedAt, isNull);
    // Nobody was sent on a break.
    expect(cubit.state.currentMatch!.players.first.sessions, hasLength(1));

    // Left for long, it does ask.
    await returnAfter(cubit, const Duration(hours: 3));
    final match = cubit.state.currentMatch!;
    await cubit.updateMatch(match.copyWith(endedAt: match.lastScoredAt));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume game'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('ending a game left unbalanced stops the red flash', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_tileWidget(tester, 0).isRoundInvalid, isTrue);
    expect(tester.binding.hasScheduledFrame, isTrue);

    await returnAfter(cubit, const Duration(hours: 2));
    expect(cubit.state.currentMatch!.endedAt, isNotNull);
    // Only settles when nothing flashes any more.
    await tester.pumpAndSettle();
    expect(_tileWidget(tester, 0).isRoundInvalid, isFalse);
    expect(find.byType(BalancePill), findsNothing);
    await _finishTimers(tester);
  });

  testWidgets('a game that ended behind the reset dialog keeps its scores', (
    tester,
  ) async {
    final cubit = await _pumpBoard(tester);
    await tester.tap(_tile(0));
    await _pumpSheet(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await _pumpSheet(tester);
    await tester.tap(find.text('Reset match'));
    await _pumpSheet(tester);

    await returnAfter(cubit, const Duration(hours: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await _pumpSheet(tester);
    expect(cubit.state.currentMatch!.scoreFor('p1'), 1);
    expect(find.textContaining('Game ended.'), findsOneWidget);
    await _finishTimers(tester);
  });

  testWidgets('the whole details page is saved as an image', (tester) async {
    await _pumpBoard(tester);
    final calls = <MethodCall>[];
    const channel = MethodChannel('gal');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'putImageBytes' ? null : true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await openDetails(tester);
    await tester.tap(find.text('Save image'));
    // Encoding the image needs real time to pass between frames.
    for (var i = 0; i < 50 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(find.text('Saved to your gallery'), findsOneWidget);

    final saved = calls.singleWhere((c) => c.method == 'putImageBytes');
    final png = ByteData.sublistView(
      (saved.arguments as Map)['bytes'] as Uint8List,
    );
    // Width and height from the PNG header, at two pixels per point.
    expect(png.getUint32(16), 1520);
    expect(png.getUint32(20), greaterThan(_screen.height * 2));
    await _finishTimers(tester);
  });

  testWidgets('table fee and items add up in game details', (tester) async {
    final cubit = await _pumpBoard(tester);
    // Two hours in, which must not change the fee that is entered.
    final started = DateTime.now().subtract(const Duration(hours: 2));
    final match = cubit.state.currentMatch!;
    await cubit.updateMatch(
      match.copyWith(
        createdAt: started,
        players: [
          for (final p in match.players)
            p.copyWith(sessions: [PlaySession(checkIn: started)]),
        ],
        rounds: [
          RoundModel(
            index: 1,
            entries: [],
            createdAt: started,
            changedAt: started.add(const Duration(hours: 2)),
          ),
        ],
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Game details'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set price'));
    await tester.pumpAndSettle();
    expect(find.text('Total table fee'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '120');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(cubit.state.currentMatch!.tableFee, 12000);
    // The header, and the total row twice.
    expect(find.text(r'$120'), findsNWidgets(3));
    // Both shares of the table, and both results.
    expect(find.text(r'-$60'), findsNWidgets(4));

    await tester.ensureVisible(
      find.byTooltip(RegExp('^Add a charge for')).first,
    );
    await tester.tap(find.byTooltip(RegExp('^Add a charge for')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meal'));
    await tester.tap(find.text(r'+$20'));
    await tester.tap(find.text(r'+$20'));
    await tester.tap(find.text(r'+$5'));
    await tester.pump();
    await tester.ensureVisible(find.text('Add'));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text(r'Meal  -$45'), findsOneWidget);
    expect(find.text(r'-$105'), findsOneWidget);
    // Two shares of the table, and the total of the player without a meal.
    expect(find.text(r'-$60'), findsNWidgets(3));
    expect(find.text('2h 0m'), findsNWidgets(2));
    // Points show even at 0.
    expect(find.text(r'$0'), findsNWidgets(2));
    // The total.
    expect(find.text(r'$165'), findsOneWidget);

    await tester.ensureVisible(find.text(r'Meal  -$45'));
    await tester.tap(find.text(r'Meal  -$45'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove'));
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(cubit.state.currentMatch!.charges, isEmpty);

    expect(find.text(r'$10/point'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Edit point value'));
    await tester.tap(find.byTooltip('Edit point value'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2,5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(cubit.state.currentMatch!.pointValue, 250);
    expect(find.text(r'$2.50/point'), findsOneWidget);
    await _finishTimers(tester);
  });
}
