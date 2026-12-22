import '../models/default_player.dart';
import '../models/match.dart';

class MatchBoardState {
  const MatchBoardState({
    required this.matches,
    this.currentMatch,
    this.loading = true,
    this.defaultPlayers = initialDefaultPlayers,
  });

  final List<MatchModel> matches;
  final MatchModel? currentMatch;
  final bool loading;

  /// Names offered when adding a player, in the order the user chose.
  final List<DefaultPlayer> defaultPlayers;

  MatchBoardState copyWith({
    List<MatchModel>? matches,
    MatchModel? currentMatch,
    bool? loading,
    List<DefaultPlayer>? defaultPlayers,
  }) {
    return MatchBoardState(
      matches: matches ?? this.matches,
      currentMatch: currentMatch ?? this.currentMatch,
      loading: loading ?? this.loading,
      defaultPlayers: defaultPlayers ?? this.defaultPlayers,
    );
  }
}
