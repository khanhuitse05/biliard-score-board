import 'package:material_ui/material_ui.dart';

import '../models/player.dart';

/// A player's name next to the color of their tile on the board.
class PlayerLabel extends StatelessWidget {
  const PlayerLabel({super.key, required this.player, required this.fontSize});

  final Player player;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Container(
          width: 10,
          height: 26,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: player.color,
          ),
        ),
        Flexible(
          child: Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fontSize),
          ),
        ),
      ],
    );
  }
}
