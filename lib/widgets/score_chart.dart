import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../models/color.dart';
import '../models/match_analytics.dart';
import '../models/play_session.dart';
import '../models/player.dart';
import '../utils/format.dart';

const _axisWidth = 38.0;
const _timeAxisHeight = 22.0;
const _topPadding = 10.0;
const _labelHeight = 17.0;

/// Line chart of every player's score over time.
///
/// Scores only move when a round ends, so lines are drawn as steps. A dashed
/// line means the player was checked out. Tap or drag to read one round.
class ScoreChart extends StatefulWidget {
  const ScoreChart({
    super.key,
    required this.analytics,
    this.height = 240,
  });

  final MatchAnalytics analytics;

  final double height;

  @override
  State<ScoreChart> createState() => _ScoreChartState();
}

class _ScoreChartState extends State<ScoreChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final layout = _ChartLayout(
          analytics: widget.analytics,
          size: Size(width, widget.height),
          labelWidth: width < 480 ? 86 : 120,
        );
        final points = widget.analytics.points;
        final selected = _selected != null && _selected! < points.length
            ? points[_selected!]
            : null;

        return MouseRegion(
          onHover: (e) => _select(layout, e.localPosition),
          onExit: (_) => setState(() => _selected = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _select(layout, d.localPosition),
            onHorizontalDragStart: (d) => _select(layout, d.localPosition),
            onHorizontalDragUpdate: (d) => _select(layout, d.localPosition),
            child: Semantics(
              label: 'Score over time. The bill above lists the final scores.',
              child: SizedBox(
                height: widget.height,
                width: width,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ScoreChartPainter(
                          layout: layout,
                          colors: Theme.of(context).colorScheme,
                          selected: selected,
                          fontFamily: DefaultTextStyle.of(
                            context,
                          ).style.fontFamily,
                        ),
                      ),
                    ),
                    if (selected != null) _buildTooltip(layout, selected),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _select(_ChartLayout layout, Offset position) {
    final points = widget.analytics.points;
    if (points.isEmpty) return;
    var nearest = 0;
    var distance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final d = (layout.x(points[i].time) - position.dx).abs();
      if (d < distance) {
        distance = d;
        nearest = i;
      }
    }
    if (nearest != _selected) setState(() => _selected = nearest);
  }

  Widget _buildTooltip(_ChartLayout layout, RoundPoint point) {
    final x = layout.x(point.time);
    final onLeft = x > layout.plot.center.dx;
    final colors = Theme.of(context).colorScheme;
    final players = [...widget.analytics.players]
      ..sort((a, b) => point.scores[b.id]!.compareTo(point.scores[a.id]!));

    return Positioned(
      top: 0,
      left: onLeft ? null : x + 10,
      right: onLeft ? layout.size.width - x + 10 : null,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              Text(
                'Round ${point.roundIndex} · '
                '${DateFormat('HH:mm').format(point.time.toLocal())}',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
              ),
              for (final p in players)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 3,
                      color: playerChartColor(p.color),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${point.scores[p.id]}',
                      style: TextStyle(color: colors.onSurface, fontSize: 13),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${p.name} '
                      '(${formatDelta(point.deltas[p.id]!)})',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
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

/// Maps times and scores to positions inside the chart.
class _ChartLayout {
  _ChartLayout({
    required this.analytics,
    required this.size,
    required this.labelWidth,
  }) : plot = Rect.fromLTRB(
         _axisWidth,
         _topPadding,
         math.max(_axisWidth + 1, size.width - labelWidth),
         size.height - _timeAxisHeight,
       ) {
    var low = 0, high = 0;
    for (final point in analytics.points) {
      for (final score in point.scores.values) {
        low = math.min(low, score);
        high = math.max(high, score);
      }
    }
    if (low == high) high = low + 1;
    scoreStep = _niceStep((high - low) / 4);
    minScore = (low / scoreStep).floor() * scoreStep;
    maxScore = (high / scoreStep).ceil() * scoreStep;
  }

  final MatchAnalytics analytics;
  final Size size;
  final double labelWidth;
  final Rect plot;
  late final int scoreStep;
  late final int minScore;
  late final int maxScore;

  static int _niceStep(double raw) {
    for (var magnitude = 1; ; magnitude *= 10) {
      for (final m in const [1, 2, 5]) {
        if (m * magnitude >= raw) return m * magnitude;
      }
    }
  }

  double x(DateTime time) {
    final span = analytics.end.difference(analytics.start).inMilliseconds;
    if (span <= 0) return plot.left;
    final t = time.difference(analytics.start).inMilliseconds / span;
    return plot.left + t.clamp(0.0, 1.0) * plot.width;
  }

  double y(int score) =>
      plot.bottom - (score - minScore) / (maxScore - minScore) * plot.height;

  /// Round clock times, at most one per 80 pixels.
  List<DateTime> get timeTicks {
    const steps = [1, 2, 5, 10, 15, 30, 60, 120, 180, 360, 720, 1440];
    final minutes = analytics.end.difference(analytics.start).inSeconds / 60;
    final maxTicks = math.max(1, plot.width ~/ 80);
    final step = steps.firstWhere(
      (s) => minutes / s <= maxTicks,
      orElse: () => (minutes / maxTicks / 1440).ceil() * 1440,
    );
    final start = analytics.start.toLocal();
    final midnight = DateTime(start.year, start.month, start.day);
    final first = (start.difference(midnight).inSeconds / 60 / step).ceil();
    return [
      for (
        var t = midnight.add(Duration(minutes: first * step));
        !t.isAfter(analytics.end);
        t = t.add(Duration(minutes: step))
      )
        t,
    ];
  }
}

class _ScoreChartPainter extends CustomPainter {
  _ScoreChartPainter({
    required this.layout,
    required this.colors,
    required this.selected,
    required this.fontFamily,
  });

  final _ChartLayout layout;
  final ColorScheme colors;
  final RoundPoint? selected;
  final String? fontFamily;

  MatchAnalytics get _analytics => layout.analytics;

  @override
  void paint(Canvas canvas, Size size) {
    _paintAxes(canvas);
    for (final player in _analytics.players) {
      _paintLine(canvas, player);
    }
    for (final player in _analytics.players) {
      _paintSessionMarks(canvas, player);
    }
    _paintSelection(canvas);
    _paintEndLabels(canvas);
  }

  void _paintAxes(Canvas canvas) {
    final plot = layout.plot;
    final grid = Paint()..color = colors.outlineVariant.withValues(alpha: 0.5);
    final zero = Paint()..color = colors.outline;

    for (
      var score = layout.minScore;
      score <= layout.maxScore;
      score += layout.scoreStep
    ) {
      final y = layout.y(score);
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        score == 0 ? zero : grid,
      );
      final label = _text('$score', colors.onSurfaceVariant, 11);
      label.paint(
        canvas,
        Offset(plot.left - 8 - label.width, y - label.height / 2),
      );
    }

    final format = DateFormat('HH:mm');
    for (final tick in layout.timeTicks) {
      final label = _text(format.format(tick), colors.onSurfaceVariant, 11);
      label.paint(
        canvas,
        Offset(layout.x(tick) - label.width / 2, plot.bottom + 7),
      );
    }
  }

  /// Score of [playerId] at [time].
  int _scoreAt(String playerId, DateTime time) {
    var score = 0;
    for (final point in _analytics.points) {
      if (point.time.isAfter(time)) break;
      score = point.scores[playerId]!;
    }
    return score;
  }

  Path _stepPath(String playerId, DateTime from, DateTime to) {
    final path = Path()
      ..moveTo(layout.x(from), layout.y(_scoreAt(playerId, from)));
    for (final point in _analytics.points) {
      if (!point.time.isAfter(from)) continue;
      if (point.time.isAfter(to)) break;
      final x = layout.x(point.time);
      // Horizontal to the round, then vertical to its new score.
      path
        ..lineTo(x, layout.y(point.scores[playerId]! - point.deltas[playerId]!))
        ..lineTo(x, layout.y(point.scores[playerId]!));
    }
    return path..lineTo(layout.x(to), layout.y(_scoreAt(playerId, to)));
  }

  void _paintLine(Canvas canvas, Player player) {
    final id = player.id;
    final sessions = player.sessions;
    final color = playerChartColor(player.color);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = color;
    final away = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color.withValues(alpha: 0.55);

    for (final (i, session) in sessions.indexed) {
      final end = session.checkOut ?? _analytics.end;
      canvas.drawPath(_stepPath(id, session.checkIn, end), paint);
      if (session.checkOut == null) continue;
      final back = i + 1 < sessions.length
          ? sessions[i + 1].checkIn
          : _analytics.end;
      _drawDashed(canvas, _stepPath(id, end, back), away);
    }
  }

  void _drawDashed(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  void _paintSessionMarks(Canvas canvas, Player player) {
    final color = playerChartColor(player.color);
    void mark(DateTime time, {required bool checkIn}) {
      final center = Offset(
        layout.x(time),
        layout.y(_scoreAt(player.id, time)),
      );
      canvas.drawCircle(center, 6.5, Paint()..color = colors.surface);
      canvas.drawCircle(center, 4.5, Paint()..color = color);
      if (checkIn) canvas.drawCircle(center, 2.5, Paint()..color = colors.surface);
    }

    // Only what happened during the match. Players who were there from the
    // first score to the last need no marker.
    bool isInMatch(DateTime time) =>
        time.isAfter(_analytics.start) && !time.isAfter(_analytics.end);
    for (final PlaySession(:checkIn, :checkOut) in player.sessions) {
      if (isInMatch(checkIn)) mark(checkIn, checkIn: true);
      if (checkOut != null && isInMatch(checkOut)) {
        mark(checkOut, checkIn: false);
      }
    }
  }

  void _paintSelection(Canvas canvas) {
    final point = selected;
    if (point == null) return;
    final x = layout.x(point.time);
    canvas.drawLine(
      Offset(x, layout.plot.top),
      Offset(x, layout.plot.bottom),
      Paint()..color = colors.outline,
    );
    for (final player in _analytics.players) {
      final center = Offset(x, layout.y(point.scores[player.id]!));
      canvas.drawCircle(center, 6, Paint()..color = colors.surface);
      canvas.drawCircle(
        center,
        4,
        Paint()..color = playerChartColor(player.color),
      );
    }
  }

  /// Names the lines at their right end. Labels that would overlap are spread
  /// out and tied back to their line with a thin connector.
  void _paintEndLabels(Canvas canvas) {
    final plot = layout.plot;
    final players = [..._analytics.players]
      ..sort((a, b) => _endScore(b).compareTo(_endScore(a)));
    final tops = <double>[];
    for (final p in players) {
      final wanted = layout.y(_endScore(p)) - _labelHeight / 2;
      tops.add(
        tops.isEmpty ? wanted : math.max(wanted, tops.last + _labelHeight),
      );
    }
    // Push back up whatever ran past the bottom of the chart.
    var limit = layout.size.height;
    for (var i = tops.length - 1; i >= 0; i--) {
      tops[i] = math.min(tops[i], limit - _labelHeight);
      limit = tops[i];
    }

    for (final (i, p) in players.indexed) {
      final color = playerChartColor(p.color);
      final centerY = tops[i] + _labelHeight / 2;
      canvas.drawLine(
        Offset(plot.right + 2, layout.y(_endScore(p))),
        Offset(plot.right + 14, centerY),
        Paint()
          ..color = color
          ..strokeWidth = 1,
      );
      canvas.drawCircle(Offset(plot.right + 17, centerY), 4, Paint()..color = color);
      final score = _text('${_endScore(p)}', colors.onSurface, 12);
      score.paint(
        canvas,
        Offset(plot.right + 26, centerY - score.height / 2),
      );
      final nameLeft = plot.right + 26 + score.width + 6;
      final name = _text(
        p.name,
        colors.onSurfaceVariant,
        11,
        maxWidth: math.max(0, layout.size.width - nameLeft),
      );
      name.paint(canvas, Offset(nameLeft, centerY - name.height / 2));
    }
  }

  int _endScore(Player p) => _scoreAt(p.id, _analytics.end);

  TextPainter _text(
    String text,
    Color color,
    double size, {
    double maxWidth = double.infinity,
  }) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontFamily: fontFamily),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
  }

  @override
  bool shouldRepaint(covariant _ScoreChartPainter oldDelegate) =>
      oldDelegate.layout.analytics != layout.analytics ||
      oldDelegate.layout.size != layout.size ||
      oldDelegate.colors != colors ||
      oldDelegate.selected != selected;
}
