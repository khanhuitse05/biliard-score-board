/// One continuous stretch of time a player was at the table.
class PlaySession {
  const PlaySession({required this.checkIn, this.checkOut});

  final DateTime checkIn;

  /// Null while the player is still at the table.
  final DateTime? checkOut;

  bool get isOpen => checkOut == null;

  PlaySession closedAt(DateTime time) => PlaySession(
    checkIn: checkIn,
    checkOut: time.isBefore(checkIn) ? checkIn : time,
  );

  Map<String, dynamic> toJson() => {
    'checkIn': checkIn.toIso8601String(),
    if (checkOut != null) 'checkOut': checkOut!.toIso8601String(),
  };

  static PlaySession fromJson(Map<String, dynamic> json) {
    final checkOut = json['checkOut'] as String?;
    return PlaySession(
      checkIn: DateTime.parse(json['checkIn'] as String),
      checkOut: checkOut == null ? null : DateTime.parse(checkOut),
    );
  }
}
