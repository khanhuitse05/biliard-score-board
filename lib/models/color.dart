import 'package:material_ui/material_ui.dart';

/// Shared palette for player backgrounds.
const List<Color> kPlayerColors = <Color>[
  Colors.purple,
  Colors.blue,
  Colors.green,
  Colors.brown,
  Colors.teal,
  Colors.indigo,
  Colors.orange,
  Colors.pink,
  Color(0xFF827717), // Olive
];

/// The color for a player joining others who already use [used]. Repeats one
/// only when all are taken, starting with the least used.
Color nextPlayerColor(Iterable<Color> used) {
  final counts = <int, int>{};
  for (final color in used) {
    counts.update(color.toARGB32(), (n) => n + 1, ifAbsent: () => 1);
  }
  int countOf(Color color) => counts[color.toARGB32()] ?? 0;
  return kPlayerColors.reduce((a, b) => countOf(b) < countOf(a) ? b : a);
}

/// Diagonal gradient used to fill a player's tile.
LinearGradient playerGradient(Color base) {
  final hsl = HSLColor.fromColor(base);
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      hsl.withLightness((hsl.lightness + 0.15).clamp(0.0, 1.0)).toColor(),
      hsl.withLightness((hsl.lightness - 0.1).clamp(0.0, 1.0)).toColor(),
      hsl.withHue((hsl.hue + 30) % 360).toColor(),
    ],
    stops: const [0.0, 0.5, 1.0],
  );
}

/// Line colors for charts on a dark background, matching [kPlayerColors] by
/// position. Checked for contrast and for color-blind readers.
const List<Color> _kPlayerChartColors = <Color>[
  Color(0xFFB23FC6),
  Color(0xFF4596F0),
  Color(0xFF45B85A),
  Color(0xFFB0522E),
  Color(0xFF00A8A0),
  Color(0xFF9887EF),
  Color(0xFFDB860F),
  Color(0xFFF0287A),
  Color(0xFF607800),
];

/// The chart line color for a player whose tile uses [tileColor].
Color playerChartColor(Color tileColor) {
  final index = kPlayerColors.indexWhere(
    (c) => c.toARGB32() == tileColor.toARGB32(),
  );
  if (index >= 0) return _kPlayerChartColors[index];
  final hsl = HSLColor.fromColor(tileColor);
  return hsl.withLightness(hsl.lightness.clamp(0.55, 0.7)).toColor();
}
