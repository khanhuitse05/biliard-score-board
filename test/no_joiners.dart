import 'dart:convert';

import 'package:score_board/models/default_player.dart';

/// Saved data where nobody joins new games, so that they start with
/// "Player 1" and "Player 2" whoever joins by default.
final Map<String, Object> noJoiners = {
  'default_players': jsonEncode([
    for (final player in initialDefaultPlayers)
      player.copyWith(inNewGame: false).toJson(),
  ]),
};
