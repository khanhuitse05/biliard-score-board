import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class OptionsSheet extends StatelessWidget {
  const OptionsSheet({
    super.key,
    this.onAddPlayer,
    this.onResetMatch,
    required this.onNewGame,
    required this.onShowHistory,
    this.onShowDetails,
    this.isRaceMode = false,
  });

  final VoidCallback? onAddPlayer;

  /// Null hides the reset option.
  final VoidCallback? onResetMatch;
  final VoidCallback onNewGame;
  final VoidCallback onShowHistory;
  final VoidCallback? onShowDetails;
  final bool isRaceMode;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Options',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            if (!isRaceMode && onAddPlayer != null)
              ListTile(
                leading: const Icon(Icons.person_add),
                title: const Text('Add new player'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                  onAddPlayer!();
                },
              ),
            ListTile(
              leading: const Icon(Icons.sports_esports_rounded),
              title: const Text('New game'),
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop();
                onNewGame();
              },
            ),
            if (onShowDetails != null)
              ListTile(
                leading: const Icon(Icons.insights_rounded),
                title: const Text('Game details'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                  onShowDetails!();
                },
              ),
            if (onResetMatch != null)
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text('Reset match'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                  onResetMatch!();
                },
              ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Show history'),
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop();
                onShowHistory();
              },
            ),
          ],
        ),
      ),
    );
  }
}
