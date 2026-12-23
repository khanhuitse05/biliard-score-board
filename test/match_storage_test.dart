import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/main.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/screens/history_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _game(int i) => _playedGame(i, Duration.zero);

Map<String, dynamic> _emptyGame(int i, {GameMode mode = GameMode.zeroSum}) =>
    (mode == GameMode.zeroSum
            ? MatchModel.createDefault()
            : MatchModel.createRaceDefault())
        .copyWith(id: 'game$i')
        .toJson();

/// A game whose last score was [ago].
Map<String, dynamic> _playedGame(
  int i,
  Duration ago, {
  GameMode mode = GameMode.zeroSum,
}) {
  final time = DateTime.now().subtract(ago);
  final match = mode == GameMode.zeroSum
      ? MatchModel.createDefault()
      : MatchModel.createRaceDefault();
  return match.copyWith(
    id: 'game$i',
    createdAt: time.subtract(const Duration(minutes: 5)),
    rounds: [
      RoundModel(
        index: 1,
        entries: [RoundEntry(playerId: 'p1', delta: 1)],
        createdAt: time,
      ),
    ],
  ).toJson();
}

/// Saved data as this version writes it.
Map<String, Object> _saved(List<Map<String, dynamic>> games) => {
  'match_order': [for (final game in games) game['id'] as String],
  for (final game in games) 'match_${game['id']}': jsonEncode(game),
};

/// Starts the app on [data], or on what the last cubit saved.
Future<MatchBoardCubit> _start([Map<String, Object>? data]) async {
  if (data != null) SharedPreferences.setMockInitialValues(data);
  final cubit = MatchBoardCubit();
  addTearDown(cubit.close);
  await cubit.load();
  return cubit;
}

List<String> _ids(MatchBoardCubit cubit) =>
    cubit.state.matches.map((m) => m.id).toList();

void main() {
  group('games saved by an older version', () {
    test('are moved to a key each', () async {
      final cubit = await _start({
        'matches': jsonEncode([_game(1), _game(2)]),
      });
      expect(_ids(cubit), ['game1', 'game2']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('match_order'), ['game1', 'game2']);
      expect(prefs.containsKey('matches'), isFalse);
      expect(_ids(await _start()), ['game1', 'game2']);
    });

    test('keep the damaged ones set aside, in their place', () async {
      final damaged = _game(2)..remove('players');
      final cubit = await _start({
        'matches_damaged': jsonEncode([_game(1), damaged, _game(3)]),
        'matches': jsonEncode([
          _game(1)..['tableFeeCents'] = 6000,
          _game(3),
          _game(4),
        ]),
      });
      expect(_ids(cubit), ['game1', 'game3', 'game4']);
      expect(cubit.state.matches.first.tableFee, 6000);
      expect(cubit.state.unreadable.single.id, 'game2');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('matches_damaged'), isFalse);
      expect(prefs.getStringList('match_order'), [
        'game1',
        'game2',
        'game3',
        'game4',
      ]);
    });

    test('are recovered from a list that is cut short', () async {
      final list = jsonEncode([
        // Brackets and quotes in names must not confuse the search.
        _game(1)..['note'] = r'a "} { \ b',
        _game(2),
        _game(3),
      ]);
      final cubit = await _start({
        'matches': list.substring(0, list.length - 20),
      });
      expect(_ids(cubit), ['game1', 'game2']);
      expect(cubit.state.unreadable, hasLength(1));
    });

    for (final saved in ['[{"id":', '{}', 'nonsense']) {
      test('open a new game when nothing is readable: "$saved"', () async {
        final cubit = await _start({'matches': saved});
        expect(cubit.state.loading, isFalse);
        expect(cubit.state.matches, hasLength(1));
        expect(saved, contains(cubit.state.unreadable.single.data));
      });
    }

    test('that were empty leave nothing damaged', () async {
      final cubit = await _start({'matches': ''});
      expect(cubit.state.matches, hasLength(1));
      expect(cubit.state.unreadable, isEmpty);
    });
  });

  group('damaged games', () {
    final broken = _game(2)..remove('players');

    test('survive changes, and return once they can be read', () async {
      final cubit = await _start(_saved([_game(1), broken, _game(3)]));
      expect(_ids(cubit), ['game1', 'game3']);
      await cubit.editMatch('game3', (m) => m.copyWith(tableFee: 100));
      await cubit.newMatch();

      // Stands in for an update that can read the game.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('match_game2', jsonEncode(_game(2)));
      final restarted = await _start();
      expect(_ids(restarted).take(3), ['game1', 'game2', 'game3']);
      expect(restarted.state.unreadable, isEmpty);
    });

    testWidgets('show in history, to copy or delete', (tester) async {
      final cubit = await _start(_saved([_game(1), broken]));
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const HistoryScreen(),
          ),
        ),
      );
      expect(find.text('1 game could not be opened'), findsOneWidget);
      expect(find.text('On board'), findsOneWidget);

      await tester.tap(find.byTooltip('Copy data'));
      await tester.pumpAndSettle();
      expect(copied, jsonEncode(broken));

      await tester.tap(find.byTooltip('Delete damaged games'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cubit.state.unreadable, hasLength(1));

      await tester.tap(find.byTooltip('Delete damaged games'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be opened'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('match_game2'), isFalse);
      expect(prefs.getStringList('match_order'), ['game1']);
    });
  });

  test('a change only saves the game it belongs to', () async {
    final cubit = await _start(_saved([_game(1), _game(2)]));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('match_game1', 'untouched');
    await cubit.updateMatch(
      cubit.state.currentMatch!.copyWith(tableFee: 1234),
    );
    expect(prefs.getString('match_game1'), 'untouched');
    expect(prefs.getString('match_game2'), contains('1234'));
  });

  test('only the latest games are kept once storage is full', () async {
    final cubit = await _start(
      _saved([for (var i = 1; i <= maxMatchHistory; i++) _game(i)]),
    );
    expect(cubit.state.matches, hasLength(maxMatchHistory));
    await cubit.newMatch();
    expect(cubit.state.matches, hasLength(maxMatchHistory));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('match_game1'), isFalse);
    final restarted = await _start();
    expect(restarted.state.matches, hasLength(maxMatchHistory));
    expect(_ids(restarted).first, 'game2');
  });

  group('a game without scores', () {
    Future<void> expectSaved(List<String> ids) async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('match_order'), ids);
      expect(
        prefs.getKeys().where((key) => key.startsWith('match_game')),
        unorderedEquals([
          for (final id in ids)
            if (id.startsWith('game')) 'match_$id',
        ]),
      );
    }

    for (final mode in GameMode.values) {
      test('is dropped for a new game: ${mode.name}', () async {
        final cubit = await _start(
          _saved([_game(1), _emptyGame(2, mode: mode)]),
        );
        expect(cubit.state.currentMatch!.id, 'game2');
        await cubit.newMatch();
        final ids = ['game1', cubit.state.currentMatch!.id];
        expect(_ids(cubit), ids);
        await expectSaved(ids);
      });
    }

    test('is dropped when another one is opened', () async {
      final cubit = await _start(_saved([_game(1), _emptyGame(2)]));
      await cubit.selectMatch(cubit.state.matches.first);
      expect(_ids(cubit), ['game1']);
      expect(cubit.state.currentMatch!.id, 'game1');
      await expectSaved(['game1']);
    });

    test('stays on the board after a restart', () async {
      final cubit = await _start(_saved([_game(1), _emptyGame(2)]));
      await cubit.editMatch('game2', (m) => m.copyWith(tableFee: 100));
      final match = (await _start()).state.currentMatch!;
      expect(match.id, 'game2');
      expect(match.tableFee, 100);
    });

    test('saved by an older version is cleaned up', () async {
      final cubit = await _start(
        _saved([_emptyGame(1), _game(2), _emptyGame(3), _game(4)]),
      );
      expect(_ids(cubit), ['game2', 'game4']);
      await expectSaved(['game2', 'game4']);
    });
  });

  group('after a restart', () {
    test('the game in play is back on the board', () async {
      final cubit = await _start(_saved([_game(1), _game(2), _game(3)]));
      expect(cubit.state.currentMatch!.id, 'game3');
      await cubit.selectMatch(cubit.state.matches[1]);
      expect((await _start()).state.currentMatch!.id, 'game2');
    });

    test('an ended game makes way for the newest', () async {
      final cubit = await _start(_saved([_game(1), _game(2)]));
      await cubit.selectMatch(cubit.state.matches.first);
      await cubit.editMatch('game1', (m) => m.ended(DateTime.now()));
      expect((await _start()).state.currentMatch!.id, 'game2');
    });

    test('a new game is on the board, and the last one is ended', () async {
      final cubit = await _start(_saved([_game(1)]));
      await cubit.newMatch();
      final id = cubit.state.currentMatch!.id;
      final restarted = await _start();
      expect(restarted.state.currentMatch!.id, id);
      expect(restarted.state.matches.first.endedAt, isNotNull);
    });

    for (final mode in GameMode.values) {
      test('a game left over an hour ago is ended: ${mode.name}', () async {
        final game = _playedGame(1, const Duration(minutes: 61), mode: mode);
        final cubit = await _start(_saved([game]));
        final match = cubit.state.currentMatch!;
        expect(match.id, 'game1');
        expect(match.endedAt, match.lastScoredAt);
        // Saved as well.
        final restarted = await _start();
        expect(restarted.state.matches.single.endedAt, match.endedAt);
      });
    }

    test('a game played within the hour goes on', () async {
      final cubit = await _start(
        _saved([_playedGame(1, const Duration(minutes: 59))]),
      );
      expect(cubit.state.currentMatch!.endedAt, isNull);
    });

    test('a game without scores goes on', () async {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final cubit = await _start(
        _saved([_emptyGame(1)..['createdAt'] = yesterday.toIso8601String()]),
      );
      expect(cubit.state.currentMatch!.endedAt, isNull);
    });
  });

  testWidgets('returning to the app ends a game left over an hour ago', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(
      _saved([_playedGame(1, Duration.zero)]),
    );
    await tester.pumpWidget(const ScoreBoardApp());
    // Pumped by hand, since the board keeps flashing while unbalanced.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final cubit = tester
        .element(find.byType(Scaffold).first)
        .read<MatchBoardCubit>();
    expect(cubit.state.currentMatch!.endedAt, isNull);

    await cubit.updateMatch(
      MatchModel.fromJson(_playedGame(1, const Duration(hours: 2))),
    );
    await tester.pump();
    expect(cubit.state.currentMatch!.endedAt, isNull);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(cubit.state.currentMatch!.endedAt, isNotNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
