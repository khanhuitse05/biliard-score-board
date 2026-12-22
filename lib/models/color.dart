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
];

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
