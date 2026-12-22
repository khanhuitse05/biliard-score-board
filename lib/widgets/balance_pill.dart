import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../utils/format.dart';

const _balancedTexts = [
  'Balanced!',
  'All square!',
  'Bú',
  'Anh xin',
  'Perfect!',
  'Của thầy',
];

/// Kept between rounds so the same text never shows twice in a row.
int _lastBalancedText = -1;

String _nextBalancedText() {
  var next = Random().nextInt(_balancedTexts.length);
  if (next == _lastBalancedText) next = (next + 1) % _balancedTexts.length;
  _lastBalancedText = next;
  return _balancedTexts[next];
}

class BalancePill extends StatefulWidget {
  const BalancePill({
    super.key,
    required this.roundTotal,
    required this.hasChanges,
    required this.isCountingDown,
    this.onTap,
  });

  final int roundTotal;
  final bool hasChanges;
  final bool isCountingDown;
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

  @override
  Widget build(BuildContext context) {
    final hasChanges = widget.hasChanges;
    final roundTotal = widget.roundTotal;
    final isInvalid = hasChanges && roundTotal != 0;
    if (!hasChanges) return const SizedBox.shrink();

    final accent = isInvalid ? Colors.redAccent : const Color(0xFF69F0AE);
    final bgColor = isInvalid
        ? Colors.red.withValues(alpha: 0.28)
        : const Color(0xE60B3D2A);
    final borderColor = accent.withValues(alpha: 0.85);
    final textColor = isInvalid ? const Color(0xFFFF5252) : accent;
    final icon = isInvalid
        ? Icons.error_outline_rounded
        : Icons.check_circle_rounded;
    final label = isInvalid ? 'DIFF: ${formatDelta(roundTotal)}' : _balancedText;

    return GestureDetector(
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          final scale = isInvalid ? _pulseAnimation.value : 1.0;
          return Transform.scale(scale: scale, child: child);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: borderColor,
              width: isInvalid ? 1.5 : 1.0,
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
              Icon(icon, size: 16, color: textColor),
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
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
