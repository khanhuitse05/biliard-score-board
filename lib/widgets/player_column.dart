import 'package:auto_size_text/auto_size_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/color.dart';
import '../models/player.dart';
import 'cheer_overlay.dart';

class PlayerColumn extends StatefulWidget {
  const PlayerColumn({
    super.key,
    required this.player,
    required this.score,
    required this.lastDelta,
    this.scoreGroup,
    this.onTapPlus,
    this.onTapMinus,
    this.onSwipeDelta,
    this.onLongPress,
    this.isRoundInvalid = false,
    this.locked = false,
    this.cheering = false,
    this.safeInsets = EdgeInsets.zero,
  });

  final Player player;
  final int score;
  final int lastDelta;
  final AutoSizeGroup? scoreGroup;
  final VoidCallback? onTapPlus;
  final VoidCallback? onTapMinus;
  final ValueChanged<int>? onSwipeDelta;
  final VoidCallback? onLongPress;
  final bool isRoundInvalid;
  final bool locked;

  /// Celebrates this player as the top scorer of the round.
  final bool cheering;

  /// Space the text keeps clear of notches and the home indicator. The
  /// background still fills the whole tile.
  final EdgeInsets safeInsets;

  @override
  State<PlayerColumn> createState() => _PlayerColumnState();
}

class _PlayerColumnState extends State<PlayerColumn>
    with SingleTickerProviderStateMixin {
  late AnimationController _flickerController;
  late Animation<double> _flickerAnimation;

  bool _isScoreIncreasing = true;

  @override
  void initState() {
    super.initState();
    _flickerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _flickerAnimation = Tween<double>(begin: 1.0, end: 0.2).animate(
      CurvedAnimation(parent: _flickerController, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(covariant PlayerColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.score != oldWidget.score) {
      _isScoreIncreasing = widget.score > oldWidget.score;
    }
    if (widget.isRoundInvalid && !_flickerController.isAnimating) {
      _flickerController.repeat(reverse: true);
    } else if (!widget.isRoundInvalid && _flickerController.isAnimating) {
      _flickerController.stop();
      _flickerController.reset();
    }
  }

  @override
  void dispose() {
    _flickerController.dispose();
    super.dispose();
  }

  void _handleTap() {
    final cb = widget.onTapPlus;
    if (cb == null) return;
    HapticFeedback.lightImpact();
    cb();
  }

  void _handleSecondaryTap() {
    final cb = widget.onTapMinus;
    if (cb == null) return;
    HapticFeedback.mediumImpact();
    cb();
  }

  @override
  Widget build(BuildContext context) {
    final insets = widget.safeInsets;
    final checkedOut = widget.player.isCheckedOut;

    final lastDeltaText = widget.lastDelta == 0
        ? null
        : (widget.lastDelta > 0
              ? '+${widget.lastDelta}'
              : '${widget.lastDelta}');

    // When round is invalid, always show red; otherwise green/positive red/negative
    final badgeBorderColor = widget.isRoundInvalid
        ? Colors.red
        : (widget.lastDelta > 0 ? Colors.green : Colors.red).withValues(
            alpha: 0.7,
          );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTap,
      onSecondaryTap: widget.onTapMinus == null ? null : _handleSecondaryTap,
      onLongPress: widget.onLongPress,
      onVerticalDragEnd: widget.onSwipeDelta == null
          ? null
          : (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity < 0) {
                HapticFeedback.lightImpact();
                widget.onSwipeDelta!(1);
              } else if (velocity > 0) {
                HapticFeedback.mediumImpact();
                widget.onSwipeDelta!(-1);
              }
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(
          gradient: playerGradient(
            checkedOut
                ? _checkedOutColor(widget.player.color)
                : widget.player.color,
          ),
        ),
        child: Stack(
          children: [
            // Score: center top portion, bounded so it never clips or overlaps bottom row
            Positioned(
              left: 12 + insets.left,
              right: 12 + insets.right,
              top: 10 + insets.top,
              bottom: 48 + insets.bottom,
              child: ClipRect(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    transitionBuilder: (child, animation) {
                      final isCurrent =
                          child.key is ValueKey<int> &&
                          (child.key as ValueKey<int>).value == widget.score;

                      final inOffset =
                          Tween<Offset>(
                            begin: Offset(0.0, _isScoreIncreasing ? 0.6 : -0.6),
                            end: Offset.zero,
                          ).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            ),
                          );

                      final outOffset =
                          Tween<Offset>(
                            begin: Offset(0.0, _isScoreIncreasing ? -0.6 : 0.6),
                            end: Offset.zero,
                          ).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeInCubic,
                            ),
                          );

                      final scale = Tween<double>(begin: 0.85, end: 1.0)
                          .animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutBack,
                            ),
                          );

                      return SlideTransition(
                        position: isCurrent ? inOffset : outOffset,
                        child: ScaleTransition(
                          scale: isCurrent
                              ? scale
                              : const AlwaysStoppedAnimation(1.0),
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: AutoSizeText(
                      '${widget.score}',
                      key: ValueKey<int>(widget.score),
                      group: widget.scoreGroup,
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha: checkedOut ? 0.4 : 1,
                        ),
                        fontSize: 140,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      maxLines: 1,
                      minFontSize: 24,
                      maxFontSize: 140,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
            // Bottom row: Name on bottom-left, Score changes on bottom-right
            Positioned(
              left: 12 + insets.left,
              right: 12 + insets.right,
              bottom: 8 + insets.bottom,
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: AutoSizeText(
                        widget.player.name,
                        maxLines: 1,
                        minFontSize: 14,
                        maxFontSize: 28,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(
                            alpha: checkedOut ? 0.6 : 0.95,
                          ),
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // Leaves some room for the name on a very narrow tile.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.7,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          transitionBuilder: (child, animation) {
                            return ScaleTransition(
                              scale: CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutBack,
                              ),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            );
                          },
                          child: checkedOut
                              ? const Padding(
                                  key: ValueKey('checked_out'),
                                  padding: EdgeInsets.only(left: 8),
                                  child: _OutBadge(),
                                )
                              : lastDeltaText == null
                              ? const SizedBox.shrink(
                                  key: ValueKey('empty_delta'),
                                )
                              : Padding(
                                  key: ValueKey<String>(lastDeltaText),
                                  padding: const EdgeInsets.only(left: 8),
                                  child: AnimatedBuilder(
                                    animation: _flickerAnimation,
                                    builder: (context, child) {
                                      return Opacity(
                                        opacity: widget.isRoundInvalid
                                            ? _flickerAnimation.value
                                            : 1.0,
                                        child: child,
                                      );
                                    },
                                    child: Container(
                                      height: 34,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.2,
                                        ),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: badgeBorderColor,
                                          width: 1.5,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        spacing: 4,
                                        children: [
                                          if (widget.cheering)
                                            const Icon(
                                              Icons.emoji_events_rounded,
                                              color: kCheerGold,
                                              size: 20,
                                            ),
                                          Text(
                                            lastDeltaText,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(child: CheerOverlay(active: widget.cheering)),
          ],
        ),
      ),
    );
  }

  /// Dark and nearly gray, with a hint of the player's own color.
  Color _checkedOutColor(Color color) => HSLColor.fromColor(
    color,
  ).withSaturation(0.08).withLightness(0.2).toColor();
}

class _OutBadge extends StatelessWidget {
  const _OutBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white38, width: 1.5),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(Icons.logout_rounded, color: Colors.white70, size: 16),
          Text('OUT', style: TextStyle(color: Colors.white70, fontSize: 16)),
        ],
      ),
    );
  }
}
