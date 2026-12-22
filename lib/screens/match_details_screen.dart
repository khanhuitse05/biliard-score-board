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
import '../widgets/score_chart.dart';

/// The bill and score chart of one Đánh Đền match.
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
  /// and then because play time grows until the first score.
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
    if (warnIfUnbalanced(context, match)) return;
    final now = DateTime.now();
    final confirmed = await confirmEndGame(
      context,
      // Ending it by hand counts the time since the last score too.
      playTime: match.ended(now).durationAt(now),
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
        _DetailsImage(match: match.autoEnded(_now)),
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
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Game details',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18),
            ),
            Text(
              _whenPlayed(match, _now),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: [..._buildActions(context, match), const SizedBox(width: 8)],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: _DetailsSections(match: match, now: _now, onChange: _edit),
        ),
      ),
    );
  }

  List<Widget> _buildActions(BuildContext context, MatchModel match) {
    final colors = Theme.of(context).colorScheme;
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
          color: colors.primary,
          onPressed: onSave,
          icon: saveIcon,
        ),
      if (match.endedAt == null)
        TextButton.icon(
          onPressed: () => _endGame(context, match),
          style: TextButton.styleFrom(foregroundColor: colors.error),
          icon: const Icon(Icons.stop_circle_outlined, size: 20),
          label: Text(isWide ? 'End game' : 'End'),
        )
      else
        TextButton.icon(
          onPressed: () => _resumeGame(context, match),
          icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
          label: Text(isWide ? 'Resume game' : 'Resume'),
        ),
    ];
  }
}

/// Date, start and end time, and time played, such as
/// `22 Dec 2026, 19:00 – 21:15 (2h 15m)`.
String _whenPlayed(MatchModel match, DateTime now) {
  final time = DateFormat('HH:mm');
  final started = match.createdAt.toLocal();
  final end = (match.effectiveEndTime ?? match.lastPlayedAt)?.toLocal();
  return '${DateFormat('d MMM yyyy').format(started)}, '
      '${time.format(started)} – ${end == null ? 'now' : time.format(end)} '
      '(${formatPlayTime(match.durationAt(now))})';
}

/// The details as they look in the saved image: nothing to tap, and a heading
/// that says which game it was.
class _DetailsImage extends StatelessWidget {
  const _DetailsImage({required this.match});

  /// A match that has ended.
  final MatchModel match;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final end = match.endedAt!;
    return MediaQuery.withNoTextScaling(
      child: Material(
        color: colors.surface,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(
                      match.gameMode.displayName,
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                  Text(
                    _whenPlayed(match, end),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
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
      children: [
        ChargesView(
          match: match,
          bill: Bill.of(match, now: now),
          onChange: onChange,
        ),
        const SizedBox(height: 28),
        const Text('Score over time', style: TextStyle(fontSize: 18)),
        const SizedBox(height: 12),
        if (analytics.points.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'The chart starts after the first round.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          ScoreChart(analytics: analytics),
          const SizedBox(height: 12),
          const _ChartKey(),
        ],
      ],
    );
  }
}

/// Explains the check in and check out marks on the chart.
class _ChartKey extends StatelessWidget {
  const _ChartKey();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        mark,
        Text(label, style: TextStyle(color: color, fontSize: 11)),
      ],
    );
    Widget dot({required bool filled}) => Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? color : null,
        border: Border.all(color: color, width: 2),
      ),
    );
    Widget dash() => Container(width: 5, height: 2, color: color);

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
