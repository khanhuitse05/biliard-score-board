import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// What can be done from the board, in a panel on the side of its menu button.
/// The rest of the board stays in view.
class OptionsPanel extends StatelessWidget {
  const OptionsPanel({
    super.key,
    required this.title,
    this.onAddPlayer,
    this.onShowDetails,
    this.onResetMatch,
    required this.onNewGame,
    required this.onShowHistory,
    required this.onShowLeaderboard,
  });

  /// Which game is on the board.
  final String title;

  /// Null hides the option, here and below.
  final VoidCallback? onAddPlayer;
  final VoidCallback? onShowDetails;
  final VoidCallback? onResetMatch;
  final VoidCallback onNewGame;
  final VoidCallback onShowHistory;
  final VoidCallback onShowLeaderboard;

  static const _width = 300.0;
  static const _minRowHeight = 42.0;
  static const _maxRowHeight = 52.0;

  /// Slides [panel] in from the left.
  static Future<void> show(BuildContext context, OptionsPanel panel) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: Duration(milliseconds: reduceMotion ? 0 : 220),
      pageBuilder: (_, _, _) =>
          Align(alignment: Alignment.centerLeft, child: panel),
      transitionBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(-1, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final insets = MediaQuery.paddingOf(context);
    final onAddPlayer = this.onAddPlayer;
    final onShowDetails = this.onShowDetails;
    final onResetMatch = this.onResetMatch;
    final thisGame = [
      if (onAddPlayer != null)
        _Option(
          icon: Icons.person_add_rounded,
          label: 'Add player',
          onTap: onAddPlayer,
        ),
      if (onShowDetails != null)
        _Option(
          icon: Icons.insights_rounded,
          label: 'Game details',
          onTap: onShowDetails,
        ),
      if (onResetMatch != null)
        _Option(
          icon: Icons.restart_alt_rounded,
          label: 'Reset match',
          isDestructive: true,
          onTap: onResetMatch,
        ),
    ];
    final allGames = [
      _Option(
        icon: Icons.sports_esports_rounded,
        label: 'New game',
        onTap: onNewGame,
      ),
      _Option(
        icon: Icons.history_rounded,
        label: 'History',
        onTap: onShowHistory,
      ),
      _Option(
        icon: Icons.leaderboard_rounded,
        label: 'Leaderboard',
        onTap: onShowLeaderboard,
      ),
    ];

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Options',
      child: GestureDetector(
        // Flung back to where it came from.
        onHorizontalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -300) {
            Navigator.of(context).pop();
          }
        },
        child: Material(
          color: colors.surface,
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.horizontal(
            right: Radius.circular(24),
          ),
          child: SizedBox(
            width: _width + insets.left,
            height: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Phones in landscape are short, so rows shrink before the
                // panel has to scroll.
                final rowHeight =
                    ((constraints.maxHeight - insets.vertical - 114) /
                            (thisGame.length + allGames.length))
                        .clamp(_minRowHeight, _maxRowHeight);
                Widget sized(_Option option) => ConstrainedBox(
                  constraints: BoxConstraints(minHeight: rowHeight),
                  child: option,
                );
                return SingleChildScrollView(
                  padding: insets.copyWith(right: 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(title: title),
                      if (thisGame.isNotEmpty) ...[
                        const _SectionLabel('This game'),
                        ...thisGame.map(sized),
                        const Divider(height: 9, indent: 20, endIndent: 20),
                      ],
                      const _SectionLabel('All games'),
                      ...allGames.map(sized),
                      const SizedBox(height: 6),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20),
            ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Text(
          text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

/// Closes the panel, then does what it says.
class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pop();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(icon, color: isDestructive ? colors.error : colors.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isDestructive ? colors.error : colors.onSurface,
                    fontSize: 16,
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
