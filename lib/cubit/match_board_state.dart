import '../models/default_player.dart';
import '../models/match.dart';

/// A saved game that is damaged, kept as the text it was saved as.
typedef UnreadableGame = ({String id, String data});

class MatchBoardState {
  const MatchBoardState({
    required this.matches,
    this.currentMatch,
    this.loading = true,
    this.defaultPlayers = initialDefaultPlayers,
    this.unreadable = const [],
  });

  final List<MatchModel> matches;
  final MatchModel? currentMatch;
  final bool loading;

  /// Names offered when adding a player, in the order the user chose.
  final List<DefaultPlayer> defaultPlayers;

  /// Kept until the user deletes them. Each start tries to read them again.
  final List<UnreadableGame> unreadable;

  MatchBoardState copyWith({
    List<MatchModel>? matches,
    MatchModel? currentMatch,
    bool? loading,
    List<DefaultPlayer>? defaultPlayers,
    List<UnreadableGame>? unreadable,
  }) {
    return MatchBoardState(
      matches: matches ?? this.matches,
      currentMatch: currentMatch ?? this.currentMatch,
      loading: loading ?? this.loading,
      defaultPlayers: defaultPlayers ?? this.defaultPlayers,
      unreadable: unreadable ?? this.unreadable,
    );
  }
}
