import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/color.dart';
import '../models/match.dart';

const _surface = Color(0xFF130E2A);
const _cardSurface = Color(0xFF1D1638);
const _raceCyan = Color(0xFF00E5FF);
const _racePink = Color(0xFFFF4081);

/// Lets the user pick which kind of game to start.
///
/// Each choice shows a miniature of the board it opens, so the two modes can
/// be told apart without reading.
class NewGameDialog extends StatelessWidget {
  const NewGameDialog({super.key});

  /// Resolves to the chosen mode, or null when dismissed.
  static Future<GameMode?> show(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog<GameMode>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: Duration(milliseconds: reduceMotion ? 0 : 220),
      pageBuilder: (_, _, _) => const NewGameDialog(),
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final sideBySide = media.size.width >= 520;
    final usableHeight = media.size.height - media.padding.vertical;
    final previewHeight = (usableHeight * (sideBySide ? 0.36 : 0.16)).clamp(
      84.0,
      165.0,
    );

    final cards = [
      _GameCard(
        title: GameMode.zeroSum.displayName,
        accent: const Color(0xFFCE7BE0),
        previewHeight: previewHeight,
        preview: const _ZeroSumPreview(),
        onTap: () => _choose(context, GameMode.zeroSum),
      ),
      _GameCard(
        title: 'Race',
        accent: _raceCyan,
        previewHeight: previewHeight,
        preview: const _RacePreview(),
        onTap: () => _choose(context, GameMode.raceToRacks),
      ),
    ];

    return Dialog(
      backgroundColor: _surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sideBySide ? 600 : 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'New game',
                      style: TextStyle(color: Colors.white, fontSize: 22),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    icon: const Icon(Icons.close_rounded),
                    color: Colors.white70,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (sideBySide)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [for (final card in cards) Expanded(child: card)],
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: cards,
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _choose(BuildContext context, GameMode mode) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(mode);
  }
}

class _GameCard extends StatefulWidget {
  const _GameCard({
    required this.title,
    required this.accent,
    required this.previewHeight,
    required this.preview,
    required this.onTap,
  });

  final String title;
  final Color accent;
  final double previewHeight;
  final Widget preview;
  final VoidCallback onTap;

  @override
  State<_GameCard> createState() => _GameCardState();
}

class _GameCardState extends State<_GameCard> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _pressed || _hovered || _focused;
    final radius = BorderRadius.circular(20);

    return Semantics(
      button: true,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: _cardSurface, borderRadius: radius),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: active
                  ? widget.accent
                  : Colors.white.withValues(alpha: 0.14),
              width: 2,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (v) => setState(() => _pressed = v),
              onHover: (v) => setState(() => _hovered = v),
              onFocusChange: (v) => setState(() => _focused = v),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: widget.previewHeight,
                    child: ExcludeSemantics(child: widget.preview),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Text(
                      widget.title,
                      style: const TextStyle(color: Colors.white, fontSize: 20),
                    ),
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

/// Miniature of the Đánh Đền board: coloured player tiles that sum to 0.
class _ZeroSumPreview extends StatelessWidget {
  const _ZeroSumPreview();

  static const _scores = ['5', '-2', '-4', '1'];

  @override
  Widget build(BuildContext context) {
    Widget tile(int i) => Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: playerGradient(kPlayerColors[i])),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FittedBox(child: _PreviewScore(_scores[i])),
        ),
      ),
    );

    Widget row(int first) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [tile(first), tile(first + 1)],
      ),
    );

    return Column(children: [row(0), row(2)]);
  }
}

/// Miniature of the race board: two neon scores around the rack log.
class _RacePreview extends StatelessWidget {
  const _RacePreview();

  // Winner of each rack so far, true for player 1. Adds up to the 5 - 3 shown.
  static const _racks = [true, false, true, true, false, true, false, true];
  static const _dotCount = 12;

  @override
  Widget build(BuildContext context) {
    Widget score(String text, Color color) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: FittedBox(child: _PreviewScore(text, color: color, glow: true)),
      ),
    );

    Widget dot(int i) {
      final color = i < _racks.length
          ? (_racks[i] ? _raceCyan : _racePink)
          : null;
      return Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: color ?? const Color(0xFF16102D),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: color ?? const Color(0xFF3A2E63)),
        ),
      );
    }

    return CustomPaint(
      painter: const _GridPainter(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          score('5', _raceCyan),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                for (var col = 0; col < 2; col++)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      for (var r = 0; r < _dotCount ~/ 2; r++)
                        dot(col * (_dotCount ~/ 2) + r),
                    ],
                  ),
              ],
            ),
          ),
          score('3', _racePink),
        ],
      ),
    );
  }
}

class _PreviewScore extends StatelessWidget {
  const _PreviewScore(this.text, {this.color = Colors.white, this.glow = false});

  final String text;
  final Color color;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: color,
        fontSize: 64,
        height: 1.1,
        shadows: glow
            ? [Shadow(color: color.withValues(alpha: 0.7), blurRadius: 14)]
            : null,
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xFF0C091A));

    final line = Paint()..color = const Color(0xFF1E1738);
    const cell = 16.0;
    for (var d = cell; d < math.max(size.width, size.height); d += cell) {
      if (d < size.width) {
        canvas.drawLine(Offset(d, 0), Offset(d, size.height), line);
      }
      if (d < size.height) {
        canvas.drawLine(Offset(0, d), Offset(size.width, d), line);
      }
    }

    for (final (color, x) in [(_raceCyan, -0.6), (_racePink, 0.6)]) {
      final glow = RadialGradient(
        center: Alignment(x, 0),
        radius: 0.9,
        colors: [color.withValues(alpha: 0.2), color.withValues(alpha: 0)],
      );
      canvas.drawRect(rect, Paint()..shader = glow.createShader(rect));
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}
