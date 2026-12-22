import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/match.dart';
import '../models/play_session.dart';
import '../models/player.dart';
import '../utils/format.dart';

/// Default names the user can quick-select when adding/editing a player.
const defaultPlayerNames = [
  'Khá',
  'Damy',
  'Bino',
  'Lú',
  'PKon',
  'James',
  'Gảy',
  'Nát',
  'Mỹ',
];

class AddPlayerSheet extends StatefulWidget {
  const AddPlayerSheet({
    super.key,
    required this.match,
    this.player,
    required this.colorForIndex,
    required this.onSave,
    this.onRemove,
    this.onTogglePresence,
    this.checkOutBlockedReason,
  });

  final MatchModel match;
  final Player? player;
  final Color Function(int index) colorForIndex;
  final void Function(MatchModel updated) onSave;
  final void Function(MatchModel updated)? onRemove;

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

  void _submit() {
    var name = _nameController.text.trim();
    if (name.isEmpty) {
      name = 'Player ${widget.match.players.length + 1}';
    } else if (name.length > 16) {
      name = name.substring(0, 16);
    }

    if (_isEdit) {
      final updatedPlayers = widget.match.players
          .map((p) => p.id == widget.player!.id ? p.copyWith(name: name) : p)
          .toList();
      widget.onSave(widget.match.copyWith(players: updatedPlayers));
    } else {
      final now = DateTime.now();
      final newPlayer = Player(
        id: now.microsecondsSinceEpoch.toString(),
        name: name,
        color: widget.colorForIndex(widget.match.players.length),
        sessions: [if (!widget.match.isRaceMode) PlaySession(checkIn: now)],
      );
      final updatedPlayers = [...widget.match.players, newPlayer];
      widget.onSave(widget.match.copyWith(players: updatedPlayers));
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
              maxLength: 16,
              inputFormatters: [
                LengthLimitingTextInputFormatter(16),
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
              children: defaultPlayerNames.map((name) {
                // Check if this name is already used by another player
                final isNameTaken = widget.match.players.any(
                  (p) =>
                      p.name == name &&
                      (_isEdit ? p.id != widget.player!.id : true),
                );
                return ActionChip(
                  label: Text(name),
                  onPressed: isNameTaken
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          _nameController.text = name;
                          _submit();
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (_isEdit && widget.onRemove != null)
                  TextButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      final updated = widget.match.copyWith(
                        players: List.from(widget.match.players)
                          ..removeWhere((p) => p.id == widget.player!.id),
                      );
                      widget.onRemove!(updated);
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
