import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../utils/format.dart';
import 'cheer_overlay.dart';

/// Shown when the winner of a balanced round has no slogan.
const balancedTexts = [
  'Balanced!',
  'Anh xin',
  'Perfect!',
  'Của thầy',
  'Đỉnh nóc',
  'Hết nước chấm',
  'Dễ như ăn kẹo',
  'Khạc chưa ae!',
  'Ra dại',
];

/// Kept between rounds so the same text never shows twice in a row.
int _lastBalancedText = -1;

String _nextBalancedText() {
  var next = Random().nextInt(balancedTexts.length);
  if (next == _lastBalancedText) next = (next + 1) % balancedTexts.length;
  _lastBalancedText = next;
  return balancedTexts[next];
}

/// Who gained the most in a balanced round. [names] has several when tied, and
/// [slogan] is empty when none of them has one.
typedef RoundWinner = ({String names, int points, String slogan});

/// Warns while a round is unbalanced, then celebrates its winner.
class BalancePill extends StatefulWidget {
  const BalancePill({
    super.key,
    required this.roundTotal,
    required this.hasChanges,
    required this.isCountingDown,
    this.winner,
    this.onTap,
  });

  final int roundTotal;
  final bool hasChanges;
  final bool isCountingDown;

  /// Shown on a gold badge. Null until it is time to celebrate.
  final RoundWinner? winner;
  final VoidCallback? onTap;

  @override
  State<BalancePill> createState() => _BalancePillState();
}

class _BalancePillState extends State<BalancePill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  String _balancedText = _nextBalancedText();

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.hasChanges && widget.roundTotal != 0) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant BalancePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isInvalid = widget.hasChanges && widget.roundTotal != 0;
    if (oldWidget.roundTotal != 0 && widget.roundTotal == 0) {
      _balancedText = _nextBalancedText();
    }
    if (isInvalid && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!isInvalid && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.reset();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _onTap() {
    if (widget.onTap == null) return;
    HapticFeedback.selectionClick();
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasChanges) return const SizedBox.shrink();
    if (widget.roundTotal == 0) {
      final winner = widget.winner;
      if (winner == null) return const SizedBox.shrink();
      return GestureDetector(
        onTap: _onTap,
        child: _WinnerBadge(
          winner: winner,
          text: winner.slogan.isEmpty ? _balancedText : winner.slogan,
        ),
      );
    }

    const accent = Colors.redAccent;
    const textColor = Color(0xFFFF5252);
    final label = 'DIFF: ${formatDelta(widget.roundTotal)}';

    return GestureDetector(
      onTap: _onTap,
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) =>
            Transform.scale(scale: _pulseAnimation.value, child: child),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accent.withValues(alpha: 0.85),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.25),
                blurRadius: 8,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: textColor,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, animation) {
                    return FadeTransition(opacity: animation, child: child);
                  },
                  child: Text(
                    label,
                    key: ValueKey<String>(label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gold badge with the winner's name, points and slogan. Bounces in once.
class _WinnerBadge extends StatelessWidget {
  const _WinnerBadge({required this.winner, required this.text});

  final RoundWinner winner;
  final String text;

  static const _foreground = Color(0xFF412402);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 600),
      builder: (context, t, child) => Opacity(
        opacity: (t * 3).clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.3 + 0.7 * Curves.easeOutBack.transform(t),
          child: child,
        ),
      ),
      child: Container(
        // No taller than the buttons beside it, which would move otherwise.
        height: 48,
        padding: const EdgeInsets.fromLTRB(14, 3, 20, 3),
        decoration: BoxDecoration(
          color: kCheerGold,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            const Icon(
              Icons.emoji_events_rounded,
              color: _foreground,
              size: 26,
            ),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLine(
                    '${winner.names} ${formatDelta(winner.points)}',
                    height: 14,
                    style: const TextStyle(
                      color: _foreground,
                      fontSize: 11,
                      height: 1.2,
                    ),
                  ),
                  _buildLine(
                    text,
                    height: 24,
                    style: const TextStyle(
                      color: _foreground,
                      fontSize: 19,
                      height: 1.25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Shrinks a long line instead of cutting it off. Each line does so on its
  /// own, so that long names leave the slogan readable.
  Widget _buildLine(
    String line, {
    required double height,
    required TextStyle style,
  }) {
    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(line, style: style),
      ),
    );
  }
}
