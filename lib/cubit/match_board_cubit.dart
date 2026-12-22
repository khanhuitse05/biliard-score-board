import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/default_player.dart';
import '../models/match.dart';
import 'match_board_state.dart';

const _storageKey = 'matches';

/// The saved data as it was before games that could not be read were dropped.
const _damagedStorageKey = 'matches_damaged';
const _defaultPlayersKey = 'default_players';
const int maxMatchHistory = 100;

class MatchBoardCubit extends Cubit<MatchBoardState> {
  MatchBoardCubit() : super(const MatchBoardState(matches: []));

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    var matches = <MatchModel>[];
    if (raw != null) {
      final (:readable, :isDamaged) = _decode(raw);
      matches = readable;
      // The next save only holds the readable games.
      if (isDamaged) await prefs.setString(_damagedStorageKey, raw);
    }
    if (matches.length > maxMatchHistory) {
      matches = matches.sublist(matches.length - maxMatchHistory);
      await _save(matches);
    }
    final defaultPlayers = _decodeDefaultPlayers(
      prefs.getString(_defaultPlayersKey),
    );
    if (matches.isEmpty) {
      final defaultMatch = MatchModel.createDefault(
        names: _newGameNames(defaultPlayers),
      );
      matches = [defaultMatch];
      await _save(matches);
    }
    final currentMatch = matches.last;
    emit(MatchBoardState(
      matches: matches,
      currentMatch: currentMatch,
      loading: false,
      defaultPlayers: defaultPlayers,
    ));
  }

  /// Reads every game it can, so one damaged game does not hide the others.
  static ({List<MatchModel> readable, bool isDamaged}) _decode(String raw) {
    final List<dynamic> decoded;
    try {
      decoded = jsonDecode(raw) as List<dynamic>;
    } catch (_) {
      return (readable: [], isDamaged: true);
    }
    final readable = <MatchModel>[];
    for (final game in decoded) {
      try {
        readable.add(MatchModel.fromJson(game as Map<String, dynamic>));
      } catch (_) {
        // Wrong types throw errors, not exceptions, so catch everything.
      }
    }
    return (
      readable: readable,
      isDamaged: readable.length < decoded.length,
    );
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

  Future<void> _save(List<MatchModel> matches) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmedMatches = matches.length > maxMatchHistory
        ? matches.sublist(matches.length - maxMatchHistory)
        : matches;
    final encoded =
        jsonEncode(trimmedMatches.map((m) => m.toJson()).toList(growable: false));
    await prefs.setString(_storageKey, encoded);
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
    await _save(list);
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
    await _save(list);
  }

  Future<void> newMatch() {
    // Prices rarely change between games, so carry them over.
    final previous = state.matches.where((m) => !m.isRaceMode);
    final names = _newGameNames(state.defaultPlayers);
    return _startMatch(
      previous.isEmpty
          ? MatchModel.createDefault(names: names)
          : MatchModel.createDefault(
              names: names,
              tableRate: previous.last.tableRate,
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
    var list = state.matches;
    // A race that never started has no result to seal. Đánh Đền always gets
    // sealed, or its table fee would keep growing.
    if (current != null &&
        current.endedAt == null &&
        (current.rounds.isNotEmpty || !current.isRaceMode)) {
      final index = list.indexWhere((m) => m.id == current.id);
      if (index >= 0) {
        list = List<MatchModel>.from(list)
          ..[index] = current.ended(DateTime.now());
      }
    }
    list = [...list, newMatch];
    await _save(list);
    emit(state.copyWith(matches: list, currentMatch: newMatch));
  }

  void selectMatch(MatchModel match) {
    // The history list may hold a version from before the latest edits.
    final latest = state.matches.firstWhere(
      (m) => m.id == match.id,
      orElse: () => match,
    );
    emit(state.copyWith(currentMatch: latest));
  }
}
