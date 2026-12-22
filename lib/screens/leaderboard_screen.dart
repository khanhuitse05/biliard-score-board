import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/match_board_cubit.dart';
import '../models/leaderboard.dart';
import '../models/match.dart';
import '../utils/format.dart';

/// Every player's results over all saved games.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  static Future<void> open(BuildContext context) {
    final cubit = context.read<MatchBoardCubit>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: const LeaderboardScreen(),
        ),
      ),
    );
  }

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late GameMode _mode;

  @override
  void initState() {
    super.initState();
    final matches = context.read<MatchBoardCubit>().state.matches;
    // Someone who only plays races should not start on an empty page.
    _mode = GameMode.values.firstWhere(
      (mode) => leaderboardOf(matches, mode).isNotEmpty,
      orElse: () => GameMode.zeroSum,
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = context.select(
      (MatchBoardCubit cubit) => cubit.state.matches,
    );
    final entries = leaderboardOf(matches, _mode);
    final isRace = _mode == GameMode.raceToRacks;
    final noteStyle = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 12,
      height: 1.5,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Leaderboard'),
        actions: [
          SegmentedButton<GameMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: GameMode.zeroSum,
                label: Text(GameMode.zeroSum.displayName),
              ),
              const ButtonSegment(
                value: GameMode.raceToRacks,
                label: Text('Race'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (selected) {
              HapticFeedback.selectionClick();
              setState(() => _mode = selected.single);
            },
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Text(
                  isRace
                      ? 'No finished races yet'
                      : 'No ended games with scores yet',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
              )
            else
              _LeaderboardTable(
                // Each mode has its own columns to sort by.
                key: ValueKey(_mode),
                entries: entries,
                columns: isRace ? _raceColumns : _zeroSumColumns,
              ),
            const SizedBox(height: 16),
            Text(
              isRace
                  ? 'Only finished races count. Names like "Player 1" are left '
                        'out.'
                  : 'Only ended games with scores count. Ending above 0 is a '
                        'win. Money comes from points, without the table fee '
                        'and charges. Names like "Player 1" are left out.',
              style: noteStyle,
            ),
          ],
        ),
      ),
    );
  }
}

class _Column {
  const _Column(this.title, {required this.value, required this.text});

  final String title;

  /// What the column sorts by, highest first.
  final num Function(LeaderboardEntry entry) value;
  final String Function(LeaderboardEntry entry) text;
}

final _winRate = _Column(
  'Win rate',
  value: (e) => e.winRate,
  text: (e) => '${(e.winRate * 100).round()}%',
);
final _time = _Column(
  'Time',
  value: (e) => e.playTime.inSeconds,
  text: (e) => formatPlayTime(e.playTime),
);

/// The first column is the one to rank by until the user picks another.
final _zeroSumColumns = [
  _Column(
    'Points',
    value: (e) => e.points,
    text: (e) => formatDelta(e.points),
  ),
  _Column(
    'Money',
    value: (e) => e.money,
    text: (e) => formatMoneyDelta(e.money),
  ),
  _winRate,
  _Column('Games', value: (e) => e.games, text: (e) => '${e.games}'),
  _time,
];
final _raceColumns = [
  _Column('Won', value: (e) => e.wins, text: (e) => '${e.wins}'),
  _winRate,
  _Column('Races', value: (e) => e.games, text: (e) => '${e.games}'),
  _Column('Racks', value: (e) => e.points, text: (e) => '${e.points}'),
  _time,
];

class _LeaderboardTable extends StatefulWidget {
  const _LeaderboardTable({
    super.key,
    required this.entries,
    required this.columns,
  });

  final List<LeaderboardEntry> entries;
  final List<_Column> columns;

  @override
  State<_LeaderboardTable> createState() => _LeaderboardTableState();
}

class _LeaderboardTableState extends State<_LeaderboardTable> {
  late _Column _sortedBy = widget.columns.first;

  Widget _buildHeader(BuildContext context, _Column column) {
    final scheme = Theme.of(context).colorScheme;
    final isSorted = column == _sortedBy;
    final color = isSorted ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: isSorted,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _sortedBy = column);
        },
        child: Container(
          height: 48,
          padding: const EdgeInsets.only(right: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isSorted)
                Icon(Icons.arrow_downward_rounded, size: 14, color: color),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  column.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ranked = [...widget.entries]
      ..sort((a, b) {
        final order = _sortedBy.value(b).compareTo(_sortedBy.value(a));
        return order != 0 ? order : a.name.compareTo(b.name);
      });
    // Players with the same result share a rank.
    int rankOf(LeaderboardEntry entry) =>
        1 +
        ranked
            .where((e) => _sortedBy.value(e) > _sortedBy.value(entry))
            .length;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: constraints.maxWidth < 600 ? 600 : constraints.maxWidth,
          child: Table(
            columnWidths: const {
              0: FixedColumnWidth(44),
              1: FlexColumnWidth(1.8),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(color: scheme.outlineVariant),
            ),
            children: [
              TableRow(
                children: [
                  const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  for (final column in widget.columns)
                    _buildHeader(context, column),
                ],
              ),
              for (final entry in ranked)
                TableRow(
                  children: [
                    Text(
                      '${rankOf(entry)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                    for (final column in widget.columns)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          column.text(entry),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 14,
                            color: column == _sortedBy
                                ? scheme.primary
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
