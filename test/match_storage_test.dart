import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/models/match.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _game(int i) =>
    (MatchModel.createDefault().toJson())..['id'] = 'game$i';

Future<MatchBoardCubit> _load(String saved) async {
  SharedPreferences.setMockInitialValues({'matches': saved});
  final cubit = MatchBoardCubit();
  addTearDown(cubit.close);
  await cubit.load();
  return cubit;
}

Future<String?> _stored(String key) async =>
    (await SharedPreferences.getInstance()).getString(key);

void main() {
  group('damaged saved data', () {
    test('only the unreadable games are skipped', () async {
      final saved = jsonEncode([
        _game(1),
        _game(2)..remove('players'),
        'not a game',
        _game(3),
      ]);
      final cubit = await _load(saved);
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.matches.map((m) => m.id), ['game1', 'game3']);
      expect(cubit.state.currentMatch!.id, 'game3');
      // Saving again drops the skipped games, so the original is set aside.
      expect(await _stored('matches_damaged'), saved);
    });

    for (final saved in ['[{"id":', '{}', '']) {
      test('nothing readable opens a new game: "$saved"', () async {
        final cubit = await _load(saved);
        expect(cubit.state.loading, isFalse);
        expect(cubit.state.matches, hasLength(1));
        expect(cubit.state.currentMatch, isNotNull);
        expect(await _stored('matches_damaged'), saved);
      });
    }

    test('healthy data is not set aside', () async {
      await _load(jsonEncode([_game(1)]));
      expect(await _stored('matches_damaged'), isNull);
    });
  });

  test('the last 100 games are kept', () async {
    final cubit = await _load(
      jsonEncode([for (var i = 1; i <= 100; i++) _game(i)]),
    );
    expect(cubit.state.matches, hasLength(100));

    await cubit.newMatch();
    final stored = jsonDecode((await _stored('matches'))!) as List<dynamic>;
    expect(stored, hasLength(100));
    expect((stored.first as Map<String, dynamic>)['id'], 'game2');
  });
}
