import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// A button that [SwipeActions] shows.
class SwipeAction {
  const SwipeAction({
    required this.icon,
    required this.label,
    required this.semanticsLabel,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  /// Also says what it applies to, for screen readers, which cannot swipe.
  final String semanticsLabel;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
}

/// Shows [actions] over the end of a row when it is swiped left.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.isOpen,
    required this.onOpenChanged,
    required this.actions,
    this.borderRadius = BorderRadius.zero,
    required this.child,
  });

  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;
  final List<SwipeAction> actions;

  /// The corners of [child], which the actions stay within.
  final BorderRadius borderRadius;
  final Widget child;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  static const _actionWidth = 96.0;

  double get _actionsWidth => _actionWidth * widget.actions.length;

  /// How far the actions have slid in, from 0 to 1.
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: widget.isOpen ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant SwipeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) _settle(widget.isOpen);
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  void _settle(bool open) =>
      _reveal.animateTo(open ? 1 : 0, curve: Curves.easeOutCubic);

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final open = velocity.abs() > 300 ? velocity < 0 : _reveal.value > 0.5;
    _settle(open);
    widget.onOpenChanged(open);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      customSemanticsActions: {
        for (final action in widget.actions)
          CustomSemanticsAction(label: action.semanticsLabel): action.onTap,
      },
      child: GestureDetector(
        onHorizontalDragUpdate: (details) =>
            _reveal.value -= details.primaryDelta! / _actionsWidth,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: () => _settle(widget.isOpen),
        child: AnimatedBuilder(
          animation: _reveal,
          builder: (context, row) => ClipRRect(
            borderRadius: widget.borderRadius,
            child: Stack(
              children: [
                row!,
                // Slides over the end of the row, so its start stays in view.
                if (_reveal.value > 0)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: (_reveal.value - 1) * _actionsWidth,
                    width: _actionsWidth,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final action in widget.actions)
                          _ActionButton(action),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(this.action);

  final SwipeAction action;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        child: Material(
          color: action.background,
          child: InkWell(
            onTap: action.onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                Icon(action.icon, color: action.foreground, size: 18),
                Flexible(
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: action.foreground, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
