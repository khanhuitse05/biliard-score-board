import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/match_board_cubit.dart';
import '../models/color.dart';
import '../models/default_player.dart';
import '../widgets/swipe_actions.dart';

/// Edits the names offered when adding a player, and picks who joins every new
/// game.
class DefaultPlayersScreen extends StatefulWidget {
  const DefaultPlayersScreen({super.key});

  static Future<void> open(BuildContext context) {
    final cubit = context.read<MatchBoardCubit>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: const DefaultPlayersScreen(),
        ),
      ),
    );
  }

  @override
  State<DefaultPlayersScreen> createState() => _DefaultPlayersScreenState();
}

class _DefaultPlayersScreenState extends State<DefaultPlayersScreen> {
  static const _maxListWidth = 760.0;

  /// The name whose actions are showing. Only one row is open at a time.
  String? _openName;

  MatchBoardCubit get _cubit => context.read<MatchBoardCubit>();

  /// The names as listed: those who join new games come first. The order
  /// within each group is kept, so new games seat players the same way.
  static List<DefaultPlayer> _grouped(List<DefaultPlayer> players) => [
    ...players.where((p) => p.inNewGame),
    ...players.where((p) => !p.inNewGame),
  ];

  List<DefaultPlayer> get _latest => _grouped(_cubit.state.defaultPlayers);

  Future<void> _add() async {
    _setOpen(null);
    final entry = await _askForName(context, _latest);
    if (entry == null || !mounted) return;
    _cubit.setDefaultPlayers([
      ..._latest,
      DefaultPlayer(entry.name, slogan: entry.slogan),
    ]);
  }

  Future<void> _edit(DefaultPlayer player) async {
    _setOpen(null);
    final entry = await _askForName(context, _latest, editing: player);
    if (entry == null || !mounted) return;
    _cubit.setDefaultPlayers([
      for (final p in _latest)
        p.name == player.name
            ? p.copyWith(name: entry.name, slogan: entry.slogan)
            : p,
    ]);
  }

  /// Moves [player] to the other group: last to join, or first of the rest.
  void _toggle(DefaultPlayer player) {
    HapticFeedback.selectionClick();
    _setOpen(null);
    final players = _latest..removeWhere((p) => p.name == player.name);
    players.insert(
      players.where((p) => p.inNewGame).length,
      player.copyWith(inNewGame: !player.inNewGame),
    );
    _cubit.setDefaultPlayers(players);
  }

  /// Moves a row of [rows], where null is the heading between the groups.
  /// Dropping a name on the other side of it changes who joins new games.
  void _move(List<DefaultPlayer?> rows, int from, int to) {
    final moved = [...rows];
    moved.insert(to, moved.removeAt(from));
    final heading = moved.indexOf(null);
    _cubit.setDefaultPlayers([
      for (final (i, player) in moved.indexed)
        if (player != null)
          heading < 0 ? player : player.copyWith(inNewGame: i < heading),
    ]);
  }

  void _delete(DefaultPlayer player) {
    HapticFeedback.mediumImpact();
    _setOpen(null);
    final cubit = _cubit;
    final players = _latest;
    final index = players.indexWhere((p) => p.name == player.name);
    if (index < 0) return;
    final removed = players.removeAt(index);
    cubit.setDefaultPlayers(players);

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('${removed.name} deleted'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              // The list may have changed since, so only put this name back.
              final latest = _grouped(cubit.state.defaultPlayers);
              if (_isTaken(removed.name, latest)) return;
              latest.insert(math.min(index, latest.length), removed);
              cubit.setDefaultPlayers(latest);
            },
          ),
        ),
      );
  }

  void _setOpen(String? name) {
    if (_openName != name) setState(() => _openName = name);
  }

  @override
  Widget build(BuildContext context) {
    final players = _grouped(
      context.select((MatchBoardCubit cubit) => cubit.state.defaultPlayers),
    );
    final joining = players.where((p) => p.inNewGame).length;
    final rows = <DefaultPlayer?>[
      ...players.take(joining),
      if (joining > 0 && joining < players.length) null,
      ...players.skip(joining),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Default names'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add name'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) => ReorderableListView.builder(
            buildDefaultDragHandles: false,
            // Keeps each switch near its name on a wide screen.
            padding: EdgeInsets.fromLTRB(
              math.max(8, (constraints.maxWidth - _maxListWidth) / 2),
              0,
              math.max(8, (constraints.maxWidth - _maxListWidth) / 2),
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            header: _GroupHeading(
              players.isEmpty
                  ? 'No names yet'
                  : joining == 0
                  ? 'Switch on who joins every new game'
                  : 'Joins new games',
            ),
            itemCount: rows.length,
            onReorderStart: (_) => _setOpen(null),
            onReorderItem: (from, to) => _move(rows, from, to),
            itemBuilder: (context, index) {
              final player = rows[index];
              if (player == null) {
                return const _GroupHeading(
                  'Everyone else',
                  key: ValueKey(#everyoneElse),
                );
              }
              return _NameRow(
                key: ValueKey(player.name),
                player: player,
                index: index,
                isOpen: _openName == player.name,
                onOpenChanged: (open) {
                  if (open) {
                    _setOpen(player.name);
                  } else if (_openName == player.name) {
                    _setOpen(null);
                  }
                },
                onToggle: () => _toggle(player),
                onEdit: () => _edit(player),
                onDelete: () => _delete(player),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Text(
          text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

/// A name with its seat in new games. Swiping it left, or holding it, shows
/// the edit and delete buttons.
class _NameRow extends StatelessWidget {
  const _NameRow({
    super.key,
    required this.player,
    required this.index,
    required this.isOpen,
    required this.onOpenChanged,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final DefaultPlayer player;

  /// Position in the list. For those who join new games, also their seat.
  final int index;
  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SwipeActions(
      isOpen: isOpen,
      onOpenChanged: onOpenChanged,
      actions: [
        SwipeAction(
          icon: Icons.edit_rounded,
          label: 'Edit',
          semanticsLabel: 'Edit ${player.name}',
          background: colors.primary,
          foreground: colors.onPrimary,
          onTap: onEdit,
        ),
        SwipeAction(
          icon: Icons.delete_outline_rounded,
          label: 'Delete',
          semanticsLabel: 'Delete ${player.name}',
          background: colors.error,
          foreground: colors.onError,
          onTap: onDelete,
        ),
      ],
      child: _buildRow(context),
    );
  }

  Widget _buildRow(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
      child: InkWell(
        onTap: isOpen ? () => onOpenChanged(false) : onToggle,
        onLongPress: () {
          HapticFeedback.mediumImpact();
          onOpenChanged(!isOpen);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    color: colors.outline,
                  ),
                ),
              ),
              _SeatBadge(seat: player.inNewGame ? index : null),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        spacing: 12,
                        children: [
                          Flexible(
                            child: Text(
                              player.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 18),
                            ),
                          ),
                          // A race is between the first two.
                          if (player.inNewGame && index < 2) const _RaceTag(),
                        ],
                      ),
                      if (player.slogan.isNotEmpty)
                        Text(
                          player.slogan,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                label: '${player.name} joins new games',
                child: Switch(
                  value: player.inNewGame,
                  onChanged: (_) => onToggle(),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// The number and tile color a player starts with, or an empty box for those
/// who do not join.
class _SeatBadge extends StatelessWidget {
  const _SeatBadge({required this.seat});

  final int? seat;

  @override
  Widget build(BuildContext context) {
    final seat = this.seat;
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: seat == null
            ? null
            : playerChartColor(kPlayerColors[seat % kPlayerColors.length]),
        borderRadius: BorderRadius.circular(10),
        border: seat == null
            ? Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
                width: 2,
              )
            : null,
      ),
      child: seat == null
          ? null
          : Text(
              '${seat + 1}',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
    );
  }
}

class _RaceTag extends StatelessWidget {
  const _RaceTag();

  static const _foreground = Color(0xFF00606D);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      decoration: BoxDecoration(
        color: const Color(0xFFDFF7FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(Icons.flag_rounded, color: _foreground, size: 14),
          Text('Race', style: TextStyle(color: _foreground, fontSize: 12)),
        ],
      ),
    );
  }
}

bool _isTaken(String name, List<DefaultPlayer> players) =>
    players.any((p) => p.name.toLowerCase() == name.toLowerCase());

/// What the name dialog asks for. The slogan is empty when left out.
typedef _NameEntry = ({String name, String slogan});

/// Asks for a name that is not in [players] yet, other than [editing] itself,
/// and an optional slogan. Resolves to null when dismissed.
Future<_NameEntry?> _askForName(
  BuildContext context,
  List<DefaultPlayer> players, {
  DefaultPlayer? editing,
}) {
  return showDialog<_NameEntry>(
    context: context,
    builder: (_) => _NameDialog(
      editing: editing,
      others: [
        for (final p in players)
          if (p != editing) p,
      ],
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.others, this.editing});

  final List<DefaultPlayer> others;
  final DefaultPlayer? editing;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.editing?.name);
  late final _sloganController = TextEditingController(
    text: widget.editing?.slogan,
  );

  @override
  void dispose() {
    _controller.dispose();
    _sloganController.dispose();
    super.dispose();
  }

  String get _name => _controller.text.trim();

  bool get _canSave => _name.isNotEmpty && !_isTaken(_name, widget.others);

  void _save() {
    if (!_canSave) return;
    HapticFeedback.selectionClick();
    Navigator.of(
      context,
    ).pop((name: _name, slogan: _sloganController.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: ListenableBuilder(
          listenable: Listenable.merge([_controller, _sloganController]),
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildBar(),
              // Only this part gives way to the keyboard, which leaves little
              // room in landscape.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const Divider(height: 1),
                      _buildField(
                        controller: _controller,
                        icon: Icons.person_outline_rounded,
                        label: 'Name',
                        maxLength: maxPlayerNameLength,
                        autofocus: true,
                        capitalization: TextCapitalization.words,
                        action: TextInputAction.next,
                        errorText: _isTaken(_name, widget.others)
                            ? 'Already in the list'
                            : null,
                      ),
                      const Divider(height: 1),
                      _buildField(
                        controller: _sloganController,
                        icon: Icons.chat_bubble_outline_rounded,
                        label: 'Slogan (optional)',
                        maxLength: maxSloganLength,
                        capitalization: TextCapitalization.sentences,
                        action: TextInputAction.done,
                        // Keeps the keyboard open when the name cannot be
                        // saved.
                        onEditingComplete: _save,
                        onClear: _sloganController.clear,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBar() {
    final isEdit = widget.editing != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
      child: Row(
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          Expanded(
            child: Text(
              isEdit ? 'Edit name' : 'New name',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17),
            ),
          ),
          FilledButton(
            onPressed: _canSave ? _save : null,
            child: Text(isEdit ? 'Save' : 'Add'),
          ),
        ],
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required IconData icon,
    required String label,
    required int maxLength,
    required TextCapitalization capitalization,
    required TextInputAction action,
    bool autofocus = false,
    String? errorText,
    VoidCallback? onEditingComplete,
    VoidCallback? onClear,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colors.primary),
          const SizedBox(width: 12),
          Expanded(
            // The hint is gone once there is text.
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                maxLength: maxLength,
                textCapitalization: capitalization,
                textInputAction: action,
                onEditingComplete: onEditingComplete,
                style: const TextStyle(fontSize: 17),
                decoration: InputDecoration(
                  hintText: label,
                  border: InputBorder.none,
                  counterText: '',
                  errorText: errorText,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ExcludeSemantics(
            child: Text(
              '${controller.text.characters.length}/$maxLength',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
          ),
          if (onClear != null && controller.text.isNotEmpty)
            IconButton(
              onPressed: onClear,
              tooltip: 'Clear slogan',
              icon: const Icon(Icons.close_rounded, size: 18),
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}
