import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/default_player.dart';
import '../models/match.dart';
import 'match_board_state.dart';

/// Ids of all saved games, oldest first. Each game is saved under its own key,
/// so a score change only writes the game it belongs to.
const _orderKey = 'match_order';
const _currentKey = 'current_match';
const _defaultPlayersKey = 'default_players';
String _gameKey(String id) => 'match_$id';

/// Where all games were saved together before, and the copy that was set aside
/// when some of them could not be read.
const _oldGamesKey = 'matches';
const _oldDamagedKey = 'matches_damaged';

/// The leaderboard only counts saved games, so this is as many as storage can
/// take. A long game is about 14 KB, and browsers allow around 5 MB in total.
const int maxMatchHistory = kIsWeb ? 250 : 500;

/// What it takes to undo deleting a game: where it was in the list, and the
/// new game that took its place if it was on the board.
typedef DeletedGame = ({MatchModel match, int index, String? replacementId});

class MatchBoardCubit extends Cubit<MatchBoardState> {
  MatchBoardCubit() : super(const MatchBoardState(matches: []));

  /// Ids as saved under [_orderKey], including games that cannot be read, so
  /// that they return to their place once they can.
  List<String> _order = [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    await _importOldGames(prefs);

    var matches = <MatchModel>[];
    final unreadable = <UnreadableGame>[];
    _order = [];
    for (final id in prefs.getStringList(_orderKey) ?? const <String>[]) {
      final data = prefs.getString(_gameKey(id));
      if (data == null) continue;
      _order.add(id);
      final match = _read(data);
      if (match != null && match.id == id) {
        matches.add(match);
      } else {
        unreadable.add((id: id, data: data));
      }
    }

    final defaultPlayers = _decodeDefaultPlayers(
      prefs.getString(_defaultPlayersKey),
    );
    if (matches.isEmpty) {
      final match = MatchModel.createDefault(
        names: _newGameNames(defaultPlayers),
      );
      matches = [match];
      _order.add(match.id);
      await _saveMatch(match);
      await _saveOrder();
    }
    // An ended game was probably only opened to look at.
    final currentId = prefs.getString(_currentKey);
    final currentMatch = matches.lastWhere(
      (m) => m.id == currentId && m.endedAt == null,
      orElse: () => matches.last,
    );
    final kept = _worthKeeping(matches, boardId: currentMatch.id);
    emit(MatchBoardState(
      matches: kept,
      currentMatch: currentMatch,
      loading: false,
      defaultPlayers: defaultPlayers,
      unreadable: unreadable,
    ));
    await _deleteDropped(from: matches, kept: kept);
    await endIdleGame();
  }

  /// Ends the game on the board, at its last score, when it was left without
  /// ending it. Meant for when the app is opened.
  Future<void> endIdleGame() async {
    final now = DateTime.now();
    final current = state.currentMatch;
    if (current == null || !current.isIdleAt(now)) return;
    await editMatch(current.id, (match) => match.autoEnded(now));
  }

  /// Moves games saved together in one list to a key each.
  static Future<void> _importOldGames(SharedPreferences prefs) async {
    if (!prefs.containsKey(_orderKey)) {
      final games = <String, String>{};
      // The set aside copy is older, so the games in use replace its versions.
      for (final key in [_oldDamagedKey, _oldGamesKey]) {
        for (final data in _split(prefs.getString(key) ?? '')) {
          games[_idOf(data) ?? 'unreadable_${data.hashCode}'] = data;
        }
      }
      if (games.isEmpty) return;
      for (final MapEntry(key: id, value: data) in games.entries) {
        await prefs.setString(_gameKey(id), data);
      }
      // Last, so that an interrupted import starts over.
      await prefs.setStringList(_orderKey, games.keys.toList());
    }
    await prefs.remove(_oldGamesKey);
    await prefs.remove(_oldDamagedKey);
  }

  /// Splits a saved list into the text of each game. Also works when the list
  /// is cut short or damaged, so the intact games in it can still be read.
  static List<String> _split(String list) {
    try {
      return [
        for (final game in jsonDecode(list) as List<dynamic>) jsonEncode(game),
      ];
    } catch (_) {
      // Not a list. Look for the games in the text instead.
    }
    final games = <String>[];
    var depth = 0;
    var start = 0;
    var inString = false;
    for (var i = 0; i < list.length; i++) {
      final char = list[i];
      if (inString) {
        if (char == r'\') {
          i++;
        } else if (char == '"') {
          inString = false;
        }
      } else if (char == '"') {
        inString = true;
      } else if (char == '{') {
        if (depth == 0) start = i;
        depth++;
      } else if (char == '}' && depth > 0) {
        depth--;
        if (depth == 0) games.add(list.substring(start, i + 1));
      }
    }
    if (depth > 0) games.add(list.substring(start));
    if (games.isEmpty && list.trim().isNotEmpty) games.add(list);
    return games;
  }

  static String? _idOf(String data) {
    try {
      return (jsonDecode(data) as Map<String, dynamic>)['id'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Null when [data] is damaged.
  static MatchModel? _read(String data) {
    try {
      return MatchModel.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (_) {
      // Wrong types throw errors, not exceptions, so catch everything.
      return null;
    }
  }

  static List<DefaultPlayer> _decodeDefaultPlayers(String? raw) {
    if (raw == null) return initialDefaultPlayers;
    try {
      return [
        for (final player in jsonDecode(raw) as List<dynamic>)
          DefaultPlayer.fromJson(player as Map<String, dynamic>),
      ];
    } catch (_) {
      return initialDefaultPlayers;
    }
  }

  static List<String> _newGameNames(List<DefaultPlayer> players) => [
    for (final player in players)
      if (player.inNewGame) player.name,
  ];

  Future<void> setDefaultPlayers(List<DefaultPlayer> players) async {
    emit(state.copyWith(defaultPlayers: players));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _defaultPlayersKey,
      jsonEncode([for (final player in players) player.toJson()]),
    );
  }

  Future<void> _saveMatch(MatchModel match) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gameKey(match.id), jsonEncode(match.toJson()));
  }

  Future<void> _saveOrder() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_orderKey, _order);
  }

  Future<void> _saveCurrent(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currentKey, id);
  }

  Future<void> _deleteSaved(Iterable<String> ids) async {
    final removed = ids.toSet();
    if (removed.isEmpty) return;
    _order = [
      for (final id in _order)
        if (!removed.contains(id)) id,
    ];
    await _saveOrder();
    final prefs = await SharedPreferences.getInstance();
    for (final id in removed) {
      await prefs.remove(_gameKey(id));
    }
  }

  /// The latest [maxMatchHistory] of the [matches] that have scores. A game
  /// without any is only kept while it is on the board.
  static List<MatchModel> _worthKeeping(
    List<MatchModel> matches, {
    required String boardId,
  }) {
    final kept = [
      for (final match in matches)
        if (match.hasScores || match.id == boardId) match,
    ];
    final extra = kept.length - maxMatchHistory;
    return extra <= 0 ? kept : kept.sublist(extra);
  }

  Future<void> _deleteDropped({
    required List<MatchModel> from,
    required List<MatchModel> kept,
  }) {
    final keptIds = {for (final match in kept) match.id};
    return _deleteSaved([
      for (final match in from)
        if (!keptIds.contains(match.id)) match.id,
    ]);
  }

  /// Deletes the games that cannot be read, for good.
  Future<void> deleteUnreadable() async {
    final ids = state.unreadable.map((game) => game.id).toList();
    emit(state.copyWith(unreadable: const []));
    await _deleteSaved(ids);
  }

  Future<void> updateMatch(MatchModel updated) async {
    final list = List<MatchModel>.from(state.matches);
    final index = list.indexWhere((m) => m.id == updated.id);
    if (index >= 0) {
      list[index] = updated;
    } else {
      list.add(updated);
    }
    // Emit before saving, so a tap that lands while saving builds on this
    // update instead of overwriting it.
    emit(state.copyWith(matches: list, currentMatch: updated));
    await _saveMatch(updated);
    if (index < 0) {
      _order.add(updated.id);
      await _saveOrder();
    }
  }

  /// Applies [edit] to the latest version of the match with [id], without
  /// changing which match is on the board.
  Future<void> editMatch(
    String id,
    MatchModel Function(MatchModel match) edit,
  ) async {
    final index = state.matches.indexWhere((m) => m.id == id);
    if (index < 0) return;
    final edited = edit(state.matches[index]);
    final list = List<MatchModel>.from(state.matches)..[index] = edited;
    emit(
      state.copyWith(
        matches: list,
        currentMatch: state.currentMatch?.id == id ? edited : null,
      ),
    );
    await _saveMatch(edited);
  }

  Future<void> newMatch() {
    // The point value rarely changes between games, so carry it over. The table
    // fee is for one game only.
    final previous = state.matches.where((m) => !m.isRaceMode);
    final names = _newGameNames(state.defaultPlayers);
    return _startMatch(
      previous.isEmpty
          ? MatchModel.createDefault(names: names)
          : MatchModel.createDefault(
              names: names,
              pointValue: previous.last.pointValue,
            ),
    );
  }

  Future<void> newRaceMatch({int raceTarget = 7}) =>
      _startMatch(
        MatchModel.createRaceDefault(
          names: _newGameNames(state.defaultPlayers),
          raceTarget: raceTarget,
        ),
      );

  Future<void> _startMatch(MatchModel newMatch) async {
    final current = state.currentMatch;
    // A game without scores has no result to seal, and is dropped below.
    if (current != null && current.endedAt == null && current.hasScores) {
      await editMatch(current.id, (match) => match.autoEnded(DateTime.now()));
    }
    // Saved before it is listed, so the list never names a missing game.
    await _saveMatch(newMatch);
    _order.add(newMatch.id);
    await _saveOrder();
    await _saveCurrent(newMatch.id);
    final matches = [...state.matches, newMatch];
    final kept = _worthKeeping(matches, boardId: newMatch.id);
    emit(state.copyWith(matches: kept, currentMatch: newMatch));
    await _deleteDropped(from: matches, kept: kept);
  }

  Future<void> selectMatch(MatchModel match) async {
    // The history list may hold a version from before the latest edits.
    final latest = state.matches.firstWhere(
      (m) => m.id == match.id,
      orElse: () => match,
    );
    final matches = state.matches;
    final kept = _worthKeeping(matches, boardId: latest.id);
    emit(state.copyWith(matches: kept, currentMatch: latest));
    await _saveCurrent(latest.id);
    await _deleteDropped(from: matches, kept: kept);
  }

  /// Deletes the game with [id]. When it is on the board, a new game of the
  /// same kind takes its place. Returns null when there is no such game.
  DeletedGame? deleteMatch(String id) {
    final index = state.matches.indexWhere((m) => m.id == id);
    if (index < 0) return null;
    final match = state.matches[index];
    MatchModel? replacement;
    if (state.currentMatch?.id == id) {
      final names = _newGameNames(state.defaultPlayers);
      replacement = match.isRaceMode
          ? MatchModel.createRaceDefault(
              names: names,
              raceTarget: match.raceTarget,
            )
          : MatchModel.createDefault(
              names: names,
              pointValue: match.pointValue,
            );
    }
    emit(
      state.copyWith(
        matches: [
          for (final m in state.matches)
            if (m.id != id) m,
          ?replacement,
        ],
        currentMatch: replacement,
      ),
    );
    _saveDeletion(id, replacement);
    return (match: match, index: index, replacementId: replacement?.id);
  }

  Future<void> _saveDeletion(String id, MatchModel? replacement) async {
    if (replacement != null) {
      _order.add(replacement.id);
      await _saveMatch(replacement);
      await _saveCurrent(replacement.id);
    }
    await _deleteSaved([id]);
  }

  /// Puts a [deleted] game back in its place. It also returns to the board,
  /// unless something else has been played or opened there since.
  Future<void> restoreMatch(DeletedGame deleted) async {
    final match = deleted.match;
    final current = state.currentMatch;
    if (current == null || state.matches.any((m) => m.id == match.id)) return;
    final board = current.id == deleted.replacementId && !current.hasScores
        ? match
        : current;

    final matches = [...state.matches];
    final index = math.min(deleted.index, matches.length);
    final next = index < matches.length
        ? _order.indexOf(matches[index].id)
        : -1;
    matches.insert(index, match);
    _order.insert(next < 0 ? _order.length : next, match.id);

    final kept = _worthKeeping(matches, boardId: board.id);
    emit(state.copyWith(matches: kept, currentMatch: board));
    // Saved before it is listed, so the list never names a missing game.
    await _saveMatch(match);
    await _saveOrder();
    await _saveCurrent(board.id);
    await _deleteDropped(from: matches, kept: kept);
  }
}
