import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/color.dart';
import '../models/player.dart';
import '../models/round.dart';
import '../utils/format.dart';

/// Corrects the points of a round that is already over. Resolves to the new
/// points by player id, which always add up to 0, or null when dismissed.
class EditRoundDialog extends StatefulWidget {
  const EditRoundDialog({
    super.key,
    required this.round,
    required this.players,
  });

  final RoundModel round;
  final List<Player> players;

  static Future<Map<String, int>?> show(
    BuildContext context, {
    required RoundModel round,
    required List<Player> players,
  }) => showDialog<Map<String, int>>(
    context: context,
    builder: (_) => EditRoundDialog(round: round, players: players),
  );

  @override
  State<EditRoundDialog> createState() => _EditRoundDialogState();
}

class _EditRoundDialogState extends State<EditRoundDialog> {
  late final Map<String, int> _scores = {
    for (final p in widget.players) p.id: widget.round.totalForPlayer(p.id),
  };

  int get _total => _scores.values.fold(0, (sum, score) => sum + score);

  bool get _isChanged => widget.players.any(
    (p) => _scores[p.id] != widget.round.totalForPlayer(p.id),
  );

  void _change(Player player, int delta) {
    HapticFeedback.selectionClick();
    setState(() => _scores[player.id] = _scores[player.id]! + delta);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = _total;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      title: Text('Correct round ${widget.round.index}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [for (final player in widget.players) _buildPlayer(player)],
        ),
      ),
      actions: [
        Text(
          total == 0
              ? 'Adds up to 0'
              : 'Off by ${formatDelta(total)}, must add up to 0',
          style: TextStyle(
            color: total == 0 ? colors.onSurfaceVariant : colors.error,
            fontSize: 13,
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: total == 0 && _isChanged
              ? () => Navigator.of(context).pop(_scores)
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _buildPlayer(Player player) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: playerChartColor(player.color),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
        ),
        IconButton(
          tooltip: '${player.name} minus 1',
          icon: const Icon(Icons.remove_circle_outline_rounded),
          onPressed: () => _change(player, -1),
        ),
        SizedBox(
          width: 52,
          child: Text(
            formatDelta(_scores[player.id]!),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
        ),
        IconButton(
          tooltip: '${player.name} plus 1',
          icon: const Icon(Icons.add_circle_outline_rounded),
          onPressed: () => _change(player, 1),
        ),
      ],
    );
  }
}
