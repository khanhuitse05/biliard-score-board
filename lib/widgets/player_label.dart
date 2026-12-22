import 'package:material_ui/material_ui.dart';

import '../models/color.dart';
import '../models/player.dart';

/// A player's name with a dot in their chart color, for dark backgrounds.
class PlayerLabel extends StatelessWidget {
  const PlayerLabel({super.key, required this.player, this.fontSize = 13});

  final Player player;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: playerChartColor(player.color),
          ),
        ),
        Flexible(
          child: Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white, fontSize: fontSize),
          ),
        ),
      ],
    );
  }
}
