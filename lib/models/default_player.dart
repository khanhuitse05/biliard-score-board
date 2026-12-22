const maxPlayerNameLength = 16;

/// A name offered when adding or editing a player.
class DefaultPlayer {
  const DefaultPlayer(this.name, {this.inNewGame = false});

  final String name;

  /// Whether this player joins every new game.
  final bool inNewGame;

  DefaultPlayer copyWith({String? name, bool? inNewGame}) => DefaultPlayer(
    name ?? this.name,
    inNewGame: inNewGame ?? this.inNewGame,
  );

  Map<String, dynamic> toJson() => {'name': name, 'inNewGame': inNewGame};

  static DefaultPlayer fromJson(Map<String, dynamic> json) => DefaultPlayer(
    json['name'] as String,
    inNewGame: json['inNewGame'] as bool? ?? false,
  );
}

/// The names to start with, until the user changes them.
const initialDefaultPlayers = [
  DefaultPlayer('Khá'),
  DefaultPlayer('Damy'),
  DefaultPlayer('Bino'),
  DefaultPlayer('Lú'),
  DefaultPlayer('PKon'),
  DefaultPlayer('James'),
  DefaultPlayer('Gảy'),
  DefaultPlayer('Nát'),
  DefaultPlayer('Mỹ'),
];
