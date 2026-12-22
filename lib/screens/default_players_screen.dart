import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/match_board_cubit.dart';
import '../models/default_player.dart';

/// Edits the names offered when adding a player, and picks who joins every new
/// game.
class DefaultPlayersScreen extends StatelessWidget {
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

  Future<void> _add(BuildContext context) async {
    final cubit = context.read<MatchBoardCubit>();
    final name = await _askForName(context, cubit.state.defaultPlayers);
    if (name == null) return;
    cubit.setDefaultPlayers([
      ...cubit.state.defaultPlayers,
      DefaultPlayer(name),
    ]);
  }

  Future<void> _rename(BuildContext context, int index) async {
    final cubit = context.read<MatchBoardCubit>();
    final players = cubit.state.defaultPlayers;
    final name = await _askForName(context, players, editing: players[index]);
    if (name == null) return;
    cubit.setDefaultPlayers(
      [...players]..[index] = players[index].copyWith(name: name),
    );
  }

  void _toggle(BuildContext context, int index) {
    HapticFeedback.selectionClick();
    final cubit = context.read<MatchBoardCubit>();
    final players = cubit.state.defaultPlayers;
    final player = players[index];
    cubit.setDefaultPlayers(
      [...players]..[index] = player.copyWith(inNewGame: !player.inNewGame),
    );
  }

  void _move(BuildContext context, int from, int to) {
    final cubit = context.read<MatchBoardCubit>();
    final players = [...cubit.state.defaultPlayers];
    players.insert(to, players.removeAt(from));
    cubit.setDefaultPlayers(players);
  }

  void _delete(BuildContext context, int index) {
    HapticFeedback.mediumImpact();
    final cubit = context.read<MatchBoardCubit>();
    final players = [...cubit.state.defaultPlayers];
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
              final latest = [...cubit.state.defaultPlayers];
              if (_isTaken(removed.name, latest)) return;
              latest.insert(math.min(index, latest.length), removed);
              cubit.setDefaultPlayers(latest);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final players = context.select(
      (MatchBoardCubit cubit) => cubit.state.defaultPlayers,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Default names'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () => _add(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add name'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ReorderableListView.builder(
          buildDefaultDragHandles: false,
          padding: const EdgeInsets.only(bottom: 24),
          header: const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Ticked players join every new game. Race uses the first two.',
            ),
          ),
          itemCount: players.length,
          onReorderItem: (from, to) => _move(context, from, to),
          itemBuilder: (context, index) {
            final player = players[index];
            return ListTile(
              key: ValueKey(player.name),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: Checkbox(
                value: player.inNewGame,
                semanticLabel: '${player.name} joins new games',
                onChanged: (_) => _toggle(context, index),
              ),
              title: Text(player.name),
              onTap: () => _toggle(context, index),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit ${player.name}',
                    icon: const Icon(Icons.edit_rounded),
                    onPressed: () => _rename(context, index),
                  ),
                  IconButton(
                    tooltip: 'Delete ${player.name}',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _delete(context, index),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

bool _isTaken(String name, List<DefaultPlayer> players) =>
    players.any((p) => p.name.toLowerCase() == name.toLowerCase());

/// Asks for a name that is not in [players] yet, other than [editing] itself.
/// Resolves to null when dismissed.
Future<String?> _askForName(
  BuildContext context,
  List<DefaultPlayer> players, {
  DefaultPlayer? editing,
}) {
  return showDialog<String>(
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

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _name => _controller.text.trim();

  bool get _canSave => _name.isNotEmpty && !_isTaken(_name, widget.others);

  void _save() {
    if (!_canSave) return;
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(_name);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.editing != null;
    return ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, _, _) => AlertDialog(
        // Little room is left above the keyboard in landscape, so the field
        // label doubles as the title.
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: maxPlayerNameLength,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          // Keeps the keyboard open when the name cannot be saved.
          onEditingComplete: _save,
          decoration: InputDecoration(
            labelText: isEdit ? 'Edit name' : 'New name',
            border: const OutlineInputBorder(),
            counterText: '',
            errorText: _isTaken(_name, widget.others)
                ? 'Already in the list'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _canSave ? _save : null,
            child: Text(isEdit ? 'Save' : 'Add'),
          ),
        ],
      ),
    );
  }
}
