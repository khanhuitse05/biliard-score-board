import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../cubit/match_board_cubit.dart';
import '../cubit/match_board_state.dart';
import '../models/bill.dart';
import '../models/match.dart';
import '../models/match_analytics.dart';
import '../utils/format.dart';
import '../utils/save_image.dart';
import '../utils/widget_image.dart';
import '../widgets/charges_view.dart';
import '../widgets/end_game_dialogs.dart';
import '../widgets/lock_toast.dart';
import '../widgets/player_label.dart';
import '../widgets/score_chart.dart';

const _background = Color(0xFF130E2A);
const _card = Color(0xFF1D1638);
const _red = Color(0xFFFF6B6B);
const _green = Color(0xFF69F0AE);

final _theme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF00E5FF),
    brightness: Brightness.dark,
    surface: _background,
  ),
  fontFamily: 'Audiowide',
  scaffoldBackgroundColor: _background,
  bottomSheetTheme: const BottomSheetThemeData(backgroundColor: _card),
  dialogTheme: const DialogThemeData(backgroundColor: _card),
  chipTheme: ChipThemeData(
    color: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.06)),
    side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: _background,
    scrolledUnderElevation: 0,
  ),
);

/// Charges, score chart and player stats of one Đánh Đền match.
class MatchDetailsScreen extends StatefulWidget {
  const MatchDetailsScreen({super.key, required this.matchId});

  final String matchId;

  static Future<void> open(BuildContext context, MatchModel match) {
    final cubit = context.read<MatchBoardCubit>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: MatchDetailsScreen(matchId: match.id),
        ),
      ),
    );
  }

  @override
  State<MatchDetailsScreen> createState() => _MatchDetailsScreenState();
}

class _MatchDetailsScreenState extends State<MatchDetailsScreen> {
  /// Shared by every figure on the screen, so that they agree. Moves on now
  /// and then because play time and the table fee grow during a match.
  DateTime _now = DateTime.now();
  late final Timer _clock;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MatchBoardCubit, MatchBoardState>(
      builder: (context, state) => _buildScreen(
        context,
        state.matches.firstWhere((m) => m.id == widget.matchId),
      ),
    );
  }

  void _edit(MatchModel Function(MatchModel match) edit) {
    context.read<MatchBoardCubit>().editMatch(widget.matchId, edit);
  }

  Future<void> _endGame(BuildContext context, MatchModel match) async {
    final now = DateTime.now();
    final confirmed = await confirmEndGame(
      context,
      playTime: match.durationAt(now),
      scoresBalanced: Bill.of(match, now: now).pointsBalanced,
    );
    if (!confirmed || !mounted) return;
    // The time shown in the dialog, not the time it was confirmed.
    _edit((m) => m.ended(now));
    setState(() => _now = DateTime.now());
  }

  Future<void> _resumeGame(BuildContext context, MatchModel match) async {
    final gap = DateTime.now().difference(match.endedAt!);
    // A quick undo needs no question, and neither does an empty table.
    final countGap =
        gap < const Duration(minutes: 1) ||
            match.players.every((p) => p.isCheckedOut)
        ? true
        : await askToCountGap(context, gap: gap);
    if (countGap == null || !mounted) return;
    _edit((m) => m.resumed(DateTime.now(), countGap: countGap));
    setState(() => _now = DateTime.now());
  }

  Future<void> _saveImage(BuildContext context, MatchModel match) async {
    setState(() {
      _isSaving = true;
      _now = DateTime.now();
    });
    String message;
    try {
      final png = await renderWidgetToPng(
        context,
        // Ended in the picture only, so it shows a time instead of "now".
        _DetailsImage(match: match.ended(_now)),
        width: 760,
      );
      final date = DateFormat('yyyy-MM-dd-HHmm').format(_now);
      message = await saveImage(png, name: 'danh-den-$date');
    } catch (e, stack) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: stack));
      message = 'Could not save the image';
    }
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (context.mounted) {
      showToast(context, message, duration: const Duration(seconds: 2));
    }
  }

  Widget _buildScreen(BuildContext context, MatchModel match) {
    return Theme(
      data: _theme,
      // Below the theme, so that the dialogs pick it up.
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Game details'),
            actions: [
              ..._buildActions(context, match),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: _DetailsSections(match: match, now: _now, onChange: _edit),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildActions(BuildContext context, MatchModel match) {
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    final onSave = _isSaving ? null : () => _saveImage(context, match);
    const saveIcon = Icon(Icons.save_alt_rounded, size: 20);
    return [
      if (isWide)
        TextButton.icon(
          onPressed: onSave,
          icon: saveIcon,
          label: const Text('Save image'),
        )
      else
        IconButton(
          tooltip: 'Save image',
          color: Theme.of(context).colorScheme.primary,
          onPressed: onSave,
          icon: saveIcon,
        ),
      if (match.endedAt == null)
        TextButton.icon(
          onPressed: () => _endGame(context, match),
          style: TextButton.styleFrom(foregroundColor: _red),
          icon: const Icon(Icons.stop_circle_outlined, size: 20),
          label: Text(isWide ? 'End game' : 'End'),
        )
      else
        TextButton.icon(
          onPressed: () => _resumeGame(context, match),
          style: TextButton.styleFrom(foregroundColor: _green),
          icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
          label: Text(isWide ? 'Resume game' : 'Resume'),
        ),
    ];
  }
}

/// The details as they look in the saved image: nothing to tap, and a heading
/// that says which game it was.
class _DetailsImage extends StatelessWidget {
  const _DetailsImage({required this.match});

  /// A match that has ended.
  final MatchModel match;

  @override
  Widget build(BuildContext context) {
    final time = DateFormat('HH:mm');
    final end = match.endedAt!;
    final started = match.createdAt.toLocal();
    return Theme(
      data: _theme,
      child: MediaQuery.withNoTextScaling(
        child: Material(
          color: _background,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Text(
                        match.gameMode.displayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                        ),
                      ),
                    ),
                    Text(
                      '${DateFormat('d MMM yyyy').format(started)}   '
                      '${time.format(started)} – '
                      '${time.format(end.toLocal())}   '
                      '${formatPlayTime(match.durationAt(end))}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                _DetailsSections(match: match, now: end),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailsSections extends StatelessWidget {
  const _DetailsSections({
    required this.match,
    required this.now,
    this.onChange,
  });

  final MatchModel match;
  final DateTime now;

  /// Null makes the sections read-only.
  final void Function(MatchModel Function(MatchModel match) edit)? onChange;

  @override
  Widget build(BuildContext context) {
    final analytics = MatchAnalytics.of(match, now: now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _Section(
          title: 'Charges',
          child: ChargesView(
            match: match,
            bill: Bill.of(match, now: now),
            onChange: onChange,
          ),
        ),
        _Section(
          title: 'Score over time',
          child: analytics.points.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text(
                    'The chart starts after the first round.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    ScoreChart(analytics: analytics, surface: _card),
                    const _ChartKey(),
                  ],
                ),
        ),
        _Section(
          title: 'Player stats',
          child: _StatsTable(analytics: analytics),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 16)),
          child,
        ],
      ),
    );
  }
}

/// Explains the check in and check out marks on the chart.
class _ChartKey extends StatelessWidget {
  const _ChartKey();

  @override
  Widget build(BuildContext context) {
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        mark,
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
    Widget dot({required bool filled}) => Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? Colors.white70 : null,
        border: Border.all(color: Colors.white70, width: 2),
      ),
    );
    Widget dash() => Container(width: 5, height: 2, color: Colors.white70);

    return Wrap(
      spacing: 18,
      runSpacing: 6,
      children: [
        item(dot(filled: false), 'Check in'),
        item(dot(filled: true), 'Check out'),
        item(
          Row(spacing: 3, children: [dash(), dash(), dash()]),
          'Away',
        ),
      ],
    );
  }
}

class _StatsTable extends StatelessWidget {
  const _StatsTable({required this.analytics});

  final MatchAnalytics analytics;

  /// Check in and check out times, with one line per visit.
  String _visits(PlayerStats stats) {
    final format = DateFormat('HH:mm');
    final openEnd = analytics.isOver ? analytics.end : null;
    return [
      for (final s in stats.player.sessions)
        [
          format.format(s.checkIn.toLocal()),
          switch (s.checkOut ?? openEnd) {
            final end? => format.format(end.toLocal()),
            null => 'now',
          },
        ].join(' – '),
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final ranked = [...analytics.stats]
      ..sort((a, b) => b.score.compareTo(a.score));
    const headers = [
      'Score',
      'Time',
      'In – out',
      'Best',
      'Worst',
      'Streak',
      'Per hour',
    ];

    Widget cell(String text, {Color color = Colors.white, double size = 13}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            text,
            textAlign: TextAlign.right,
            style: TextStyle(color: color, fontSize: size),
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: constraints.maxWidth < 640 ? 640 : constraints.maxWidth,
          child: Table(
            columnWidths: const {
              0: FlexColumnWidth(2),
              3: FlexColumnWidth(1.8),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            children: [
              TableRow(
                children: [
                  const SizedBox.shrink(),
                  for (final h in headers)
                    cell(h, color: Colors.white70, size: 11),
                ],
              ),
              for (final s in ranked)
                TableRow(
                  children: [
                    PlayerLabel(player: s.player),
                    cell('${s.score}'),
                    cell(formatPlayTime(s.playTime)),
                    cell(_visits(s), size: 12),
                    cell(formatDelta(s.bestRound)),
                    cell(formatDelta(s.worstRound)),
                    cell('${s.longestWinStreak}'),
                    cell(
                      s.scorePerHour == null
                          ? '–'
                          : formatDelta(s.scorePerHour!.round()),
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
