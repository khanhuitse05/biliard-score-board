/// Something a player owes on top of the table fee, such as a drink.
class Charge {
  const Charge({
    required this.id,
    required this.playerId,
    required this.label,
    required this.amount,
  });

  final String id;
  final String playerId;
  final String label;

  /// In cents.
  final int amount;

  Map<String, dynamic> toJson() => {
    'id': id,
    'playerId': playerId,
    'label': label,
    'amount': amount,
  };

  static Charge fromJson(Map<String, dynamic> json) => Charge(
    id: json['id'] as String,
    playerId: json['playerId'] as String,
    label: json['label'] as String,
    amount: (json['amount'] as num).toInt(),
  );
}
