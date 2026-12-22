import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/match.dart';
import 'match_board_state.dart';

const _storageKey = 'matches';
const int maxMatchHistory = 20;

class MatchBoardCubit extends Cubit<MatchBoardState> {
  MatchBoardCubit() : super(const MatchBoardState(matches: []));

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    List<MatchModel> matches = [];
    if (raw != null) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      matches = decoded
          .map((e) => MatchModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    // Trim to last 20 matches if needed
    if (matches.length > maxMatchHistory) {
      matches = matches.sublist(matches.length - maxMatchHistory);
      await _save(matches);
    }
    if (matches.isEmpty) {
      final defaultMatch = MatchModel.createDefault();
      matches = [defaultMatch];
      await _save(matches);
    }
    final currentMatch = matches.last;
    emit(MatchBoardState(
      matches: matches,
      currentMatch: currentMatch,
      loading: false,
    ));
  }

  Future<void> _save(List<MatchModel> matches) async {
    final prefs = await SharedPreferences.getInstance();
    // Keep only the last 20 matches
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
    return _startMatch(
      previous.isEmpty
          ? MatchModel.createDefault()
          : MatchModel.createDefault(
              tableRate: previous.last.tableRate,
              pointValue: previous.last.pointValue,
            ),
    );
  }

  Future<void> newRaceMatch({int raceTarget = 7}) =>
      _startMatch(MatchModel.createRaceDefault(raceTarget: raceTarget));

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
