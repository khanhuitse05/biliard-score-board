import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../cubit/match_board_cubit.dart';
import '../models/match.dart';
import '../widgets/lock_toast.dart';
import 'leaderboard_screen.dart';
import 'match_details_screen.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
    super.key,
    required this.matches,
    required this.currentMatchId,
  });

  final List<MatchModel> matches;
  final String? currentMatchId;

  @override
  Widget build(BuildContext context) {
    final sortedMatches = List<MatchModel>.from(matches)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          TextButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              LeaderboardScreen.open(context);
            },
            icon: const Icon(Icons.leaderboard_rounded, size: 20),
            label: const Text('Leaderboard'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView.builder(
        itemCount: sortedMatches.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return const _UnreadableGames();
          final match = sortedMatches[index - 1];
          final isCurrent = match.id == currentMatchId;
          final isRace = match.isRaceMode;

          return ListTile(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isRace
                        ? const Color(0xFF00E5FF).withValues(alpha: 0.15)
                        : Colors.purple.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isRace
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.6)
                          : Colors.purple.withValues(alpha: 0.6),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    isRace ? 'Race to ${match.raceTarget}' : 'Đánh Đền',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isRace ? const Color(0xFF00E5FF) : Colors.purple[300],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    DateFormat('y d MMM - HH:mm').format(
                      (match.startedAt ?? match.createdAt).toLocal(),
                    ),
                    style: TextStyle(
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isCurrent)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'ACTIVE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_summaryForMatch(match)),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        match.formattedDuration,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            trailing: isRace
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    tooltip: 'Game details',
                    icon: const Icon(Icons.insights_rounded),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      MatchDetailsScreen.open(context, match);
                    },
                  ),
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop(match);
            },
          );
        },
      ),
    );
  }

  String _summaryForMatch(MatchModel match) {
    if (match.isRaceMode) {
      final winner = match.raceWinner;
      return match.players.map((p) {
        final score = match.scoreFor(p.id);
        final isWinner = winner != null && winner.id == p.id;
        return '${p.name}: $score${isWinner ? ' 🏆' : ''}';
      }).join('   •   ');
    }
    return match.players
        .map((p) => '${p.name}: ${match.scoreFor(p.id)}')
        .join('\n');
  }
}


/// Tells about saved games that are damaged. Takes no space without any.
class _UnreadableGames extends StatelessWidget {
  const _UnreadableGames();

  Future<void> _copy(BuildContext context) async {
    final games = context.read<MatchBoardCubit>().state.unreadable;
    await Clipboard.setData(
      ClipboardData(text: games.map((game) => game.data).join('\n')),
    );
    if (context.mounted) showToast(context, 'Copied');
  }

  Future<void> _delete(BuildContext context) async {
    final cubit = context.read<MatchBoardCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete damaged games?'),
        content: const Text(
          'They will be gone for good. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await cubit.deleteUnreadable();
  }

  @override
  Widget build(BuildContext context) {
    final count = context.select(
      (MatchBoardCubit cubit) => cubit.state.unreadable.length,
    );
    if (count == 0) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Icons.warning_amber_rounded),
      title: Text(
        count == 1
            ? '1 game could not be opened'
            : '$count games could not be opened',
      ),
      subtitle: const Text(
        'Damaged, but still saved. The app tries again each time it starts.',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Copy data',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () => _copy(context),
          ),
          IconButton(
            tooltip: 'Delete damaged games',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _delete(context),
          ),
        ],
      ),
    );
  }
}
