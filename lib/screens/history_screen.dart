import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../cubit/match_board_cubit.dart';
import '../models/color.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../utils/format.dart';
import '../widgets/lock_toast.dart';
import '../widgets/swipe_actions.dart';
import 'leaderboard_screen.dart';
import 'match_details_screen.dart';

/// All games with scores by day, latest first. Pops with the game to open on
/// the board.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  /// Null shows the games of every mode.
  GameMode? _mode;

  /// The game whose delete button is showing. Only one is open at a time.
  String? _openId;

  void _setOpen(String? id) {
    if (_openId != id) setState(() => _openId = id);
  }

  void _delete(MatchModel match) {
    HapticFeedback.mediumImpact();
    _setOpen(null);
    final cubit = context.read<MatchBoardCubit>();
    final deleted = cubit.deleteMatch(match.id);
    if (deleted == null) return;

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('Game deleted'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => cubit.restoreMatch(deleted),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // Game details can end or resume a game, so follow the latest versions.
    final state = context.watch<MatchBoardCubit>().state;
    final matches = [
      for (final match in state.matches)
        if (match.hasScores && (_mode == null || match.gameMode == _mode))
          match,
    ]..sort((a, b) => _playedAt(b).compareTo(_playedAt(a)));
    final now = DateTime.now();

    final filter = SegmentedButton<GameMode?>(
      showSelectedIcon: false,
      segments: [
        const ButtonSegment(value: null, label: Text('All')),
        ButtonSegment(
          value: GameMode.zeroSum,
          label: Text(GameMode.zeroSum.displayName),
        ),
        const ButtonSegment(value: GameMode.raceToRacks, label: Text('Race')),
      ],
      selected: {_mode},
      onSelectionChanged: (selected) {
        HapticFeedback.selectionClick();
        setState(() {
          _mode = selected.single;
          _openId = null;
        });
      },
    );
    // Narrow windows and large text leave no room beside the title.
    final media = MediaQuery.of(context);
    final filterBelow =
        media.size.width - media.padding.horizontal <
        media.textScaler.scale(500);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        bottom: filterBelow
            ? PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: SizedBox(
                  height: 56,
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: filter,
                    ),
                  ),
                ),
              )
            : null,
        actions: [
          if (!filterBelow) filter,
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Leaderboard',
            color: Theme.of(context).colorScheme.primary,
            icon: const Icon(Icons.leaderboard_rounded),
            onPressed: () {
              HapticFeedback.selectionClick();
              LeaderboardScreen.open(context);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        // The list scrolls behind the home indicator instead of stopping there.
        bottom: false,
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          itemCount: matches.isEmpty ? 2 : matches.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) return const _UnreadableGames();
            if (matches.isEmpty) return _NoGames(mode: _mode);
            final match = matches[index - 1];
            final day = DateUtils.dateOnly(_playedAt(match));
            final startsDay =
                index == 1 ||
                day != DateUtils.dateOnly(_playedAt(matches[index - 2]));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (startsDay) _DayHeader(day: day, now: now),
                _GameCard(
                  key: ValueKey(match.id),
                  match: match,
                  isOnBoard: match.id == state.currentMatch?.id,
                  isOpen: match.id == _openId,
                  onOpenChanged: (open) {
                    if (open) {
                      _setOpen(match.id);
                    } else if (_openId == match.id) {
                      _setOpen(null);
                    }
                  },
                  onDelete: () => _delete(match),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

DateTime _playedAt(MatchModel match) =>
    (match.startedAt ?? match.createdAt).toLocal();

class _NoGames extends StatelessWidget {
  const _NoGames({required this.mode});

  final GameMode? mode;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Text(
        switch (mode) {
          null => 'No games yet',
          GameMode.zeroSum => 'No ${GameMode.zeroSum.displayName} games yet',
          GameMode.raceToRacks => 'No races yet',
        },
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 16),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.now});

  final DateTime day;
  final DateTime now;

  String get _label {
    if (DateUtils.isSameDay(day, now)) return 'Today';
    if (DateUtils.isSameDay(day, DateTime(now.year, now.month, now.day - 1))) {
      return 'Yesterday';
    }
    return DateFormat(
      day.year == now.year ? 'EEE d MMM' : 'EEE d MMM y',
    ).format(day);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(
          _label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

/// One game with everyone's score. Opens it on the board when tapped. Swiping it
/// left, or holding it, shows the delete button.
class _GameCard extends StatelessWidget {
  const _GameCard({
    super.key,
    required this.match,
    required this.isOnBoard,
    required this.isOpen,
    required this.onOpenChanged,
    required this.onDelete,
  });

  static const _radius = BorderRadius.all(Radius.circular(12));

  final MatchModel match;
  final bool isOnBoard;

  /// Whether the delete button is showing.
  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final time = DateFormat('HH:mm').format(_playedAt(match));
    final played = formatPlayTime(match.duration);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SwipeActions(
        isOpen: isOpen,
        onOpenChanged: onOpenChanged,
        borderRadius: _radius,
        actions: [
          SwipeAction(
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            semanticsLabel: 'Delete game',
            background: colors.error,
            foreground: colors.onError,
            onTap: onDelete,
          ),
        ],
        child: Material(
          color: colors.surfaceContainerLowest,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: _radius,
            side: BorderSide(
              color: isOnBoard ? colors.primary : colors.outlineVariant,
            ),
          ),
          child: InkWell(
            onTap: isOpen
                ? () => onOpenChanged(false)
                : () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop(match);
                  },
            onLongPress: () {
              HapticFeedback.mediumImpact();
              onOpenChanged(!isOpen);
            },
            child: Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Reaches the edge, so that the icon in its button lines up
                  // with the scores.
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              match.isRaceMode
                                  ? 'Race to ${match.raceTarget}'
                                  : match.gameMode.displayName,
                              style: const TextStyle(fontSize: 15),
                            ),
                            Text(
                              '$time · $played',
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isOnBoard) const _OnBoardBadge(),
                      if (match.isRaceMode)
                        SizedBox.square(
                          dimension: 48,
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      else
                        IconButton(
                          tooltip: 'Game details',
                          color: colors.primary,
                          icon: const Icon(Icons.insights_rounded),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            MatchDetailsScreen.open(context, match);
                          },
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: _Scores(match: match),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks the game that the board shows, which may have ended.
class _OnBoardBadge extends StatelessWidget {
  const _OnBoardBadge();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'On board',
        style: TextStyle(color: colors.onPrimaryContainer, fontSize: 12),
      ),
    );
  }
}

/// Everyone's score, highest first, in equal columns. Takes as few rows as fit,
/// filled evenly so that nobody ends up alone on the last one.
class _Scores extends StatelessWidget {
  const _Scores({required this.match});

  static const _gap = 8.0;
  static const _minWidth = 140.0;

  final MatchModel match;

  @override
  Widget build(BuildContext context) {
    final scores = {for (final p in match.players) p.id: match.scoreFor(p.id)};
    final order = {for (final (i, p) in match.players.indexed) p.id: i};
    final players = [...match.players]
      ..sort((a, b) {
        final byScore = scores[b.id]!.compareTo(scores[a.id]!);
        // Sorting does not keep ties in place by itself.
        return byScore != 0 ? byScore : order[a.id]!.compareTo(order[b.id]!);
      });
    if (players.isEmpty) return const SizedBox.shrink();

    final best = scores[players.first.id]!;
    final raceWinner = match.raceWinner;
    bool isTop(Player player) => match.isRaceMode
        ? player.id == raceWinner?.id
        : best > 0 && scores[player.id] == best;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitting = ((constraints.maxWidth + _gap) / (_minWidth + _gap))
            .floor()
            .clamp(1, players.length);
        final rows = (players.length / fitting).ceil();
        final columns = (players.length / rows).ceil();
        final width = (constraints.maxWidth - _gap * (columns - 1)) / columns;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final player in players)
              SizedBox(
                // Rounded down, so that rounding never breaks the row early.
                width: width.floorToDouble(),
                child: _Score(
                  player: player,
                  score: match.isRaceMode
                      ? '${scores[player.id]}'
                      : formatDelta(scores[player.id]!),
                  isTop: isTop(player),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Score extends StatelessWidget {
  const _Score({
    required this.player,
    required this.score,
    required this.isTop,
  });

  final Player player;
  final String score;

  /// Won the race, or has the most points in a Đánh Đền game.
  final bool isTop;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isTop
            ? kTopScoreColor
            : Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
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
              style: const TextStyle(fontSize: 14),
            ),
          ),
          const SizedBox(width: 8),
          Text(score, style: const TextStyle(fontSize: 16)),
        ],
      ),
    );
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
