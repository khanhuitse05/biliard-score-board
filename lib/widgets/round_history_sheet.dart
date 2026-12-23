import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/color.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/round.dart';
import '../utils/format.dart';
import 'edit_round_dialog.dart';

const _numberWidth = 40.0;
const _timeWidth = 60.0;

/// Narrower than this, names cannot be told apart any more.
const _minPlayerWidth = 76.0;
const _sidePadding = 20.0;

/// The points of every played round, latest first, with a column per player.
class RoundHistorySheet extends StatefulWidget {
  const RoundHistorySheet({
    super.key,
    required this.match,
    required this.onShowDetails,
    this.onEdit,
  });

  final MatchModel match;
  final VoidCallback onShowDetails;

  /// Applies a corrected round to the latest version of the match. Null makes
  /// the rounds read-only.
  final void Function(MatchModel Function(MatchModel match) edit)? onEdit;

  static Future<void> show(
    BuildContext context, {
    required MatchModel match,
    required VoidCallback onShowDetails,
    void Function(MatchModel Function(MatchModel match) edit)? onEdit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxWidth: 800,
        // Leaves some of the board to tap on to close the sheet.
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      builder: (_) => RoundHistorySheet(
        match: match,
        onShowDetails: onShowDetails,
        onEdit: onEdit,
      ),
    );
  }

  @override
  State<RoundHistorySheet> createState() => _RoundHistorySheetState();
}

class _RoundHistorySheetState extends State<RoundHistorySheet> {
  late MatchModel match = widget.match;

  Future<void> _editRound(RoundModel round) async {
    HapticFeedback.selectionClick();
    final scores = await EditRoundDialog.show(
      context,
      round: round,
      players: match.players,
    );
    if (scores == null || !mounted) return;
    MatchModel edit(MatchModel match) =>
        match.withRoundScores(round.index, scores);
    widget.onEdit!(edit);
    setState(() => match = edit(match));
  }

  /// Latest first. The last round is still being played until the game ends.
  List<RoundModel> get _playedRounds {
    final rounds = match.rounds;
    if (rounds.isEmpty) return const [];
    final isLastPlayed =
        match.endedAt != null && rounds.last.entries.any((e) => e.delta != 0);
    return rounds
        .take(isLastPlayed ? rounds.length : rounds.length - 1)
        .toList()
        .reversed
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final rounds = _playedRounds;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          roundCount: rounds.length,
          canEdit: widget.onEdit != null,
          onShowDetails: widget.onShowDetails,
        ),
        if (rounds.isEmpty)
          Padding(
            padding: EdgeInsets.only(
              top: 32,
              bottom: 48 + MediaQuery.paddingOf(context).bottom,
            ),
            child: const Text(
              'No rounds played yet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
          )
        else
          Flexible(
            child: _RoundTable(
              players: match.players,
              rounds: rounds,
              onEditRound: widget.onEdit == null ? null : _editRound,
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.roundCount,
    required this.canEdit,
    required this.onShowDetails,
  });

  final int roundCount;
  final bool canEdit;
  final VoidCallback onShowDetails;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_sidePadding, 6, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Rounds', style: TextStyle(fontSize: 20)),
                if (roundCount > 0)
                  Text(
                    '$roundCount played',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                if (roundCount > 0 && canEdit)
                  Text(
                    'Tap a round to correct it',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop();
              onShowDetails();
            },
            icon: const Icon(Icons.insights_rounded, size: 20),
            label: const Text('Details'),
          ),
          IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

/// Names stay on top while the rounds scroll. With more players than fit, both
/// scroll sideways together.
class _RoundTable extends StatelessWidget {
  const _RoundTable({
    required this.players,
    required this.rounds,
    required this.onEditRound,
  });

  final List<Player> players;
  final List<RoundModel> rounds;
  final ValueChanged<RoundModel>? onEditRound;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(
            constraints.maxWidth,
            2 * _sidePadding +
                _numberWidth +
                _timeWidth +
                players.length * _minPlayerWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
                child: _NamesRow(players: players),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(
                    _sidePadding,
                    2,
                    _sidePadding,
                    12 + MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: rounds.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 5, thickness: 1),
                  itemBuilder: (_, index) {
                    final onEditRound = this.onEditRound;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onEditRound == null
                          ? null
                          : () => onEditRound(rounds[index]),
                      child: _RoundRow(round: rounds[index], players: players),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NamesRow extends StatelessWidget {
  const _NamesRow({required this.players});

  final List<Player> players;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const SizedBox(width: _numberWidth + _timeWidth),
          for (final player in players)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: playerChartColor(player.color),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundRow extends StatelessWidget {
  const _RoundRow({required this.round, required this.players});

  final RoundModel round;
  final List<Player> players;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final deltas = [for (final p in players) round.totalForPlayer(p.id)];
    final best = deltas.fold(0, math.max);

    return Row(
      children: [
        SizedBox(
          width: _numberWidth,
          child: Text(
            '${round.index}',
            textAlign: TextAlign.center,
            semanticsLabel: 'Round ${round.index}',
            style: const TextStyle(fontSize: 14),
          ),
        ),
        SizedBox(
          width: _timeWidth,
          child: Text(
            DateFormat('HH:mm').format(round.createdAt.toLocal()),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
          ),
        ),
        for (final (i, delta) in deltas.indexed)
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: delta > 0 && delta == best ? kTopScoreColor : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                formatDelta(delta),
                // The names are out of reach for a screen reader in the rows.
                semanticsLabel: '${players[i].name} ${formatDelta(delta)}',
                style: TextStyle(
                  fontSize: 17,
                  color: switch (delta) {
                    > 0 => const Color(0xFF1B6E33),
                    < 0 => colors.error,
                    _ => colors.onSurfaceVariant,
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}
