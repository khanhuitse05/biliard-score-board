import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../cubit/match_board_cubit.dart';
import '../models/default_player.dart';
import '../models/color.dart';
import '../models/match.dart';
import '../models/play_session.dart';
import '../models/player.dart';
import '../screens/default_players_screen.dart';
import '../utils/format.dart';

/// Needs a [MatchBoardCubit] above it for the default names.
class AddPlayerSheet extends StatefulWidget {
  const AddPlayerSheet({
    super.key,
    required this.match,
    this.player,
    required this.onSave,
    this.onRemove,
    this.onTogglePresence,
    this.checkOutBlockedReason,
  });

  final MatchModel match;
  final Player? player;

  /// Applies an edit to the latest version of the match, which may have moved
  /// on to a new round since this sheet opened.
  final void Function(MatchModel Function(MatchModel match) edit) onSave;

  /// Removes the player. Null hides the button.
  final VoidCallback? onRemove;

  /// Checks the player in or out, keeping the name typed so far. Null hides
  /// the check in section.
  final void Function(String name)? onTogglePresence;

  /// Why the player cannot check out right now, or null when they can.
  final String? checkOutBlockedReason;

  @override
  State<AddPlayerSheet> createState() => _AddPlayerSheetState();
}

class _AddPlayerSheetState extends State<AddPlayerSheet> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.player?.name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.player != null;

  /// Whether another player in the match already has this name.
  bool _isNameTaken(String name) => widget.match.players.any(
    (p) => p.name == name && p.id != widget.player?.id,
  );

  /// "Player 3" for the third player, or the next number nobody has.
  static String _unusedName(List<Player> players) {
    var number = players.length + 1;
    while (players.any((p) => p.name == 'Player $number')) {
      number++;
    }
    return 'Player $number';
  }

  void _submit() {
    var name = _nameController.text.trim();
    if (name.length > maxPlayerNameLength) {
      name = name.substring(0, maxPlayerNameLength);
    }

    if (_isEdit) {
      widget.onSave(
        (match) => match.copyWith(
          players: [
            for (final p in match.players)
              if (p.id == widget.player!.id && name.isNotEmpty)
                p.copyWith(name: name)
              else
                p,
          ],
        ),
      );
    } else {
      final now = DateTime.now();
      widget.onSave(
        (match) => match.copyWith(
          players: [
            ...match.players,
            Player(
              id: now.microsecondsSinceEpoch.toString(),
              name: name.isEmpty ? _unusedName(match.players) : name,
              color: nextPlayerColor(match.players.map((p) => p.color)),
              sessions: [if (!match.isRaceMode) PlaySession(checkIn: now)],
            ),
          ],
        ),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _togglePresence() {
    HapticFeedback.mediumImpact();
    final typed = _nameController.text.trim();
    widget.onTogglePresence!(typed.isEmpty ? widget.player!.name : typed);
    Navigator.of(context).pop();
  }

  Widget _buildPresence(BuildContext context) {
    final player = widget.player!;
    final out = player.isCheckedOut;
    final blockedReason = out ? null : widget.checkOutBlockedReason;
    final scheme = Theme.of(context).colorScheme;
    final time = DateFormat('HH:mm');
    final session = player.sessions.last;
    final played = formatPlayTime(widget.match.playTimeFor(player));

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  out
                      ? 'Out at ${time.format(session.checkOut!.toLocal())}'
                      : 'In since ${time.format(session.checkIn.toLocal())}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  blockedReason ?? 'Total time $played',
                  style: TextStyle(
                    fontSize: 13,
                    color: blockedReason == null
                        ? scheme.onSurfaceVariant
                        : scheme.error,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: blockedReason == null ? _togglePresence : null,
            icon: Icon(out ? Icons.login_rounded : Icons.logout_rounded),
            label: Text(out ? 'Check in' : 'Check out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final defaultPlayers = context.select(
      (MatchBoardCubit cubit) => cubit.state.defaultPlayers,
    );
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: math.max(media.viewInsets.bottom, media.padding.bottom),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isEdit ? 'Edit player' : 'Add player',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (_isEdit && widget.onTogglePresence != null) ...[
              _buildPresence(context),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _nameController,
              maxLength: maxPlayerNameLength,
              inputFormatters: [
                LengthLimitingTextInputFormatter(maxPlayerNameLength),
              ],
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
              ),
              // autofocus: !_isEdit,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final DefaultPlayer(:name) in defaultPlayers)
                  ActionChip(
                    label: Text(name),
                    onPressed: _isNameTaken(name)
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            _nameController.text = name;
                            _submit();
                          },
                  ),
                IconButton(
                  tooltip: 'Edit default names',
                  icon: const Icon(Icons.edit_rounded),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    DefaultPlayersScreen.open(context);
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (_isEdit && widget.onRemove != null)
                  TextButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      widget.onRemove!();
                      if (mounted) Navigator.of(context).pop();
                    },
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Remove'),
                  )
                else
                  const SizedBox.shrink(),
                Row(
                  spacing: 16,
                  children: [
                    TextButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pop();
                      },
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 48),
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        _submit();
                      },
                      child: Text(_isEdit ? 'Save' : 'Add'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
