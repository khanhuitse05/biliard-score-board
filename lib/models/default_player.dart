const maxPlayerNameLength = 16;
const maxSloganLength = 24;

/// A name offered when adding or editing a player.
class DefaultPlayer {
  const DefaultPlayer(this.name, {this.slogan = '', this.inNewGame = false});

  final String name;

  /// Shown when this player wins a balanced round. Empty when they have none.
  final String slogan;

  /// Whether this player joins every new game.
  final bool inNewGame;

  DefaultPlayer copyWith({String? name, String? slogan, bool? inNewGame}) =>
      DefaultPlayer(
        name ?? this.name,
        slogan: slogan ?? this.slogan,
        inNewGame: inNewGame ?? this.inNewGame,
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'slogan': slogan,
    'inNewGame': inNewGame,
  };

  static DefaultPlayer fromJson(Map<String, dynamic> json) {
    final name = json['name'] as String;
    return DefaultPlayer(
      name,
      // Lists saved before slogans existed get the initial ones.
      slogan:
          json['slogan'] as String? ?? initialDefaultPlayers.sloganOf(name),
      inNewGame: json['inNewGame'] as bool? ?? false,
    );
  }
}

extension DefaultPlayerSlogans on List<DefaultPlayer> {
  /// The slogan of the player called [name], or empty when there is none.
  String sloganOf(String name) {
    final wanted = name.trim().toLowerCase();
    for (final player in this) {
      if (player.name.toLowerCase() == wanted) return player.slogan;
    }
    return '';
  }
}

/// The names to start with, until the user changes them.
const initialDefaultPlayers = [
  DefaultPlayer('Khá', slogan: 'Anh xin', inNewGame: true),
  DefaultPlayer('Damy', slogan: 'Bơ già dừa xin', inNewGame: true),
  DefaultPlayer('Bino', slogan: 'Của thầy'),
  DefaultPlayer('Lú', slogan: 'Lụm'),
  DefaultPlayer('PKon', slogan: 'Xời'),
  DefaultPlayer('James', slogan: 'Khạc!'),
  DefaultPlayer('Gảy', slogan: 'Gãy sao được'),
  DefaultPlayer('Nát', slogan: 'Nát cả bàn'),
];
