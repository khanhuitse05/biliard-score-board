import 'package:intl/intl.dart' show NumberFormat;


/// Short play time such as `1h 25m`, `25m` or `<1m`.
String formatPlayTime(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);
  if (hours > 0) return '${hours}h ${minutes}m';
  return minutes > 0 ? '${minutes}m' : '<1m';
}

/// Signed score such as `+5`, `-3` or `0`.
String formatDelta(int value) => value > 0 ? '+$value' : '$value';

final _wholeDollars = NumberFormat('#,##0', 'en');
final _dollarsAndCents = NumberFormat('#,##0.00', 'en');

/// Amount in cents as dollars, such as `$10`, `$2.50` or `-$30`.
String formatMoney(int cents) {
  final amount = cents.abs();
  final format = amount % 100 == 0 ? _wholeDollars : _dollarsAndCents;
  return '${cents < 0 ? '-' : ''}\$${format.format(amount / 100)}';
}

/// Money a player gains or owes, such as `+$10`, `-$30` or `$0`.
String formatMoneyDelta(int cents) =>
    '${cents > 0 ? '+' : ''}${formatMoney(cents)}';
