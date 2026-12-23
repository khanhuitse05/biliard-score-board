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

/// Adds a player, or edits [player], in a card with the color of their tile.
///
/// Needs a [MatchBoardCubit] above it for the default names.
class PlayerDialog extends StatefulWidget {
  const PlayerDialog({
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
  /// on to a new round since this dialog opened.
  final void Function(MatchModel Function(MatchModel match) edit) onSave;

  /// Removes the player. Null hides the button.
  final VoidCallback? onRemove;

  /// Checks the player in or out, keeping the name typed so far. Null hides
  /// the check in section.
  final void Function(String name)? onTogglePresence;

  /// Why the player cannot check out right now, or null when they can.
  final String? checkOutBlockedReason;

  static Future<void> show(BuildContext context, PlayerDialog dialog) {
    final cubit = context.read<MatchBoardCubit>();
    return showDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(value: cubit, child: dialog),
    );
  }

  @override
  State<PlayerDialog> createState() => _PlayerDialogState();
}

class _PlayerDialogState extends State<PlayerDialog> {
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

  /// Adding needs no more than a name. An edit can still be checked, or undone
  /// by closing the dialog.
  void _useName(String name) {
    HapticFeedback.selectionClick();
    _nameController.value = TextEditingValue(
      text: name,
      selection: TextSelection.collapsed(offset: name.length),
    );
    if (!_isEdit) _submit();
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
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                out
                    ? 'Out at ${time.format(session.checkOut!.toLocal())}'
                    : 'In since ${time.format(session.checkIn.toLocal())}',
                style: const TextStyle(fontSize: 15),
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
          FilledButton.tonalIcon(
            onPressed: blockedReason == null ? _togglePresence : null,
            icon: Icon(out ? Icons.login_rounded : Icons.logout_rounded),
            label: Text(out ? 'Check in' : 'Check out'),
          ),
        ],
      ),
    );
  }

  Widget _buildName(BuildContext context) {
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: TextField(
            controller: _nameController,
            inputFormatters: [
              LengthLimitingTextInputFormatter(maxPlayerNameLength),
            ],
            decoration: const InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 28),
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            _submit();
          },
          child: Text(_isEdit ? 'Save' : 'Add'),
        ),
      ],
    );
  }

  Widget _buildDefaultNames(BuildContext context) {
    final defaultPlayers = context.select(
      (MatchBoardCubit cubit) => cubit.state.defaultPlayers,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final DefaultPlayer(:name) in defaultPlayers)
          ActionChip(
            label: Text(name),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onPressed: _isNameTaken(name) ? null : () => _useName(name),
          ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    final onRemove = widget.onRemove;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              DefaultPlayersScreen.open(context);
            },
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Edit default names'),
          ),
          if (_isEdit && onRemove != null)
            TextButton.icon(
              onPressed: () {
                HapticFeedback.mediumImpact();
                onRemove();
                Navigator.of(context).pop();
              },
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              label: const Text('Remove'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              title: player?.name ?? 'New player',
              score: player == null
                  ? null
                  : '${widget.match.scoreFor(player.id)}',
              color:
                  player?.color ??
                  nextPlayerColor(widget.match.players.map((p) => p.color)),
            ),
            // Only this part gives way to the keyboard.
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildName(context),
                    if (player != null && widget.onTogglePresence != null) ...[
                      const SizedBox(height: 10),
                      _buildPresence(context),
                    ],
                    const SizedBox(height: 12),
                    _buildDefaultNames(context),
                    const SizedBox(height: 4),
                    _buildFooter(context),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Looks like the player's tile on the board.
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.score,
    required this.color,
  });

  final String title;

  /// Null for a new player.
  final String? score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final score = this.score;
    final foreground =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: playerGradient(color)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: foreground, fontSize: 22),
              ),
            ),
            if (score != null)
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Text(
                  score,
                  style: TextStyle(color: foreground, fontSize: 28),
                ),
              ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              color: foreground,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
