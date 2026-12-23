import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/match.dart';
import '../utils/format.dart';
import 'lock_toast.dart';

/// Warns when [match] cannot end yet because its open round does not add up to
/// 0. Returns whether it did.
bool warnIfUnbalanced(BuildContext context, MatchModel match) {
  // An ended game cannot be corrected without resuming it.
  if (match.endedAt != null || !match.isRoundUnbalanced) return false;
  HapticFeedback.heavyImpact();
  showToast(
    context,
    'Scores are off by ${formatDelta(match.currentRound!.roundTotal)}. '
    'Balance this round first.',
    duration: const Duration(seconds: 3),
    isWarning: true,
  );
  return true;
}

/// Asks before ending the game. True when the user confirms.
Future<bool> confirmEndGame(
  BuildContext context, {
  required Duration playTime,
  required bool scoresBalanced,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('End game?'),
      content: Text(
        [
          'Play time is ${formatPlayTime(playTime)}, up to the last score.',
          if (!scoresBalanced) 'Scores do not add up to 0 yet.',
          'You can resume the game later.',
        ].join(' '),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            HapticFeedback.mediumImpact();
            Navigator.of(ctx).pop(true);
          },
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: const Text('End game'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Asks whether the time since the last score was still play time. Returns
/// null when the user does not want to resume after all.
Future<bool?> askToCountGap(BuildContext context, {required Duration gap}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Resume game'),
      content: Text(
        'The last score was ${formatPlayTime(gap)} ago. '
        'Count that time as play time?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('No, it was a break'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Yes, count it'),
        ),
      ],
    ),
  );
}
