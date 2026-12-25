import 'dart:async';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/match_board_cubit.dart';
import '../cubit/match_board_state.dart';
import '../models/default_player.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/round.dart';
import '../widgets/balance_pill.dart';
import '../widgets/lock_button.dart';
import '../widgets/end_game_dialogs.dart';
import '../widgets/lock_toast.dart';
import '../widgets/new_game_dialog.dart';
import '../widgets/options_panel.dart';
import '../widgets/player_column.dart';
import '../widgets/player_dialog.dart';
import '../widgets/race_match_content.dart';
import '../widgets/reset_match_dialog.dart';
import '../widgets/round_button.dart';
import '../widgets/round_history_sheet.dart';
import 'leaderboard_screen.dart';
import 'match_details_screen.dart';

class MatchScreen extends StatelessWidget {
  const MatchScreen({super.key, required this.onOpenHistory});

  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MatchBoardCubit, MatchBoardState>(
      builder: (context, state) {
        final current = state.currentMatch!;
        if (current.isRaceMode) {
          return RaceMatchContent(
            match: current,
            onOpenHistory: onOpenHistory,
          );
        }
        final match = current.ensureCurrentRound();
        return _MatchContent(match: match, onOpenHistory: onOpenHistory);
      },
    );
  }
}

class _MatchContent extends StatefulWidget {
  const _MatchContent({required this.match, required this.onOpenHistory});

  final MatchModel match;
  final VoidCallback onOpenHistory;

  @override
  State<_MatchContent> createState() => _MatchContentState();
}

class _MatchContentState extends State<_MatchContent>
    with TickerProviderStateMixin {
  final _scoreGroup = AutoSizeGroup();

  /// Incremented on every score change to signal LockButton to restart its
  /// countdown animation.
  int _countdownResetTrigger = 0;

  /// Incremented when user taps while locked, triggering LockButton shake animation.
  int _lockFlickerTrigger = 0;

  /// When true, all score editing and player management is disabled.
  bool _isLocked = false;

  /// Players celebrated as top scorers of the balanced round. They keep their
  /// trophy until the next score change.
  Set<String> _cheeringIds = const {};
  Timer? _cheerTimer;

  late final AnimationController _errorFlashController;
  late final Animation<double> _errorFlashAnimation;
  Timer? _errorFlashTimer;

  @override
  void initState() {
    super.initState();
    _errorFlashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _errorFlashAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _errorFlashController, curve: Curves.easeInOut),
    );
    _cheerOpenRound();
  }

  @override
  void didUpdateWidget(covariant _MatchContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    // No score change will come to stop the flash in these cases.
    if (widget.match.id != oldWidget.match.id || widget.match.endedAt != null) {
      _stopErrorFlash();
    }
    if (widget.match.id != oldWidget.match.id) {
      _stopCheering();
      _isLocked = false;
      _cheerOpenRound();
    } else if (oldWidget.match.endedAt != null && match.endedAt == null) {
      _cheerOpenRound();
    }
  }

  @override
  void dispose() {
    _cheerTimer?.cancel();
    _errorFlashTimer?.cancel();
    _errorFlashController.dispose();
    super.dispose();
  }

  MatchModel get match => widget.match;

  void _toggleLock() {
    setState(() {
      _isLocked = !_isLocked;
    });
  }

  void _triggerLockFlicker() {
    if (_isLocked) {
      setState(() {
        _lockFlickerTrigger++;
      });
    }
  }

  void _update(BuildContext context, MatchModel updated) {
    context.read<MatchBoardCubit>().updateMatch(updated);
  }

  /// Like [_update], but for sheets and dialogs that can stay open while the
  /// match moves on.
  void _edit(
    BuildContext context,
    MatchModel Function(MatchModel match) edit,
  ) {
    context.read<MatchBoardCubit>().editMatch(match.id, edit);
  }

  void _stopErrorFlash() {
    _errorFlashTimer?.cancel();
    _errorFlashController.stop();
    _errorFlashController.reset();
  }

  void _stopCheering() {
    _cheerTimer?.cancel();
    _cheeringIds = const {};
  }

  void _cheer(RoundModel round) {
    final winners = round.topScorerIds;
    if (winners.isEmpty) return;
    setState(() => _cheeringIds = winners);
  }

  /// Waits a moment before cheering, since scores also pass through balanced
  /// totals while they are still being entered.
  void _scheduleCheer(RoundModel round) {
    _cheerTimer?.cancel();
    if (round.roundTotal != 0) return;
    _cheerTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) _cheer(round);
    });
  }

  /// For a round that was already balanced when its game was opened or resumed,
  /// since no score change will come to start the cheer.
  void _cheerOpenRound() {
    if (_currentRoundHasChanges) _scheduleCheer(match.rounds.last);
  }

  void _showEndedToast(BuildContext context) => showToast(
    context,
    'Game ended. Resume it in Game details.',
    duration: const Duration(seconds: 3),
  );

  void _changeScore(BuildContext context, Player player, int delta) {
    // Stop any ongoing error flash immediately when user edits the score
    _stopErrorFlash();

    if (_isLocked) {
      showToast(context, 'Screen locked');
      _triggerLockFlicker();
      return;
    }
    if (this.match.endedAt != null) {
      _showEndedToast(context);
      return;
    }
    if (player.isCheckedOut) {
      showToast(context, '${player.name} is out. Hold to check in.');
      return;
    }
    _stopCheering();
    // Two taps can land in one frame, before this widget gets the new match.
    final match = context
        .read<MatchBoardCubit>()
        .state
        .currentMatch!
        .ensureCurrentRound();
    final rounds = List<RoundModel>.from(match.rounds);
    RoundModel current;
    if (rounds.isEmpty) {
      current = RoundModel(index: 1, entries: [], createdAt: DateTime.now());
      rounds.add(current);
    } else {
      current = rounds.last;
    }

    final entries = List<RoundEntry>.from(current.entries);
    final idx = entries.indexWhere((e) => e.playerId == player.id);
    if (idx >= 0) {
      final existing = entries[idx];
      entries[idx] = RoundEntry(
        playerId: existing.playerId,
        delta: existing.delta + delta,
      );
    } else {
      entries.add(RoundEntry(playerId: player.id, delta: delta));
    }

    final updatedRound = RoundModel(
      index: current.index,
      entries: entries,
      createdAt: current.createdAt,
      changedAt: DateTime.now(),
    );
    rounds[rounds.length - 1] = updatedRound;

    final updatedMatch = match.copyWith(rounds: rounds);
    _update(context, updatedMatch);

    // Signal RoundButton that a score changed
    _countdownResetTrigger++;

    // Schedule error flash: wait 2s, then flash red if round is still invalid
    _scheduleErrorFlash(updatedMatch);
    _scheduleCheer(updatedRound);
  }

  void _scheduleErrorFlash(MatchModel updatedMatch) {
    _errorFlashTimer?.cancel();
    final rounds = updatedMatch.rounds;
    final isInvalid =
        rounds.isNotEmpty &&
        rounds.last.entries.any((e) => e.delta != 0) &&
        rounds.last.roundTotal != 0;

    if (isInvalid) {
      _errorFlashTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          _errorFlashController.repeat(reverse: true);
        }
      });
    }
  }

  void _onCountdownComplete() {
    if (!mounted) return;

    final currentMatch = context.read<MatchBoardCubit>().state.currentMatch;
    if (currentMatch == null) return;

    final rounds = currentMatch.rounds;
    if (rounds.isEmpty) return;

    final lastRound = rounds.last;
    final roundTotal = lastRound.roundTotal;

    // Only auto-advance if round total is 0 (valid round)
    if (roundTotal != 0) return;

    // Only advance if at least one player had a non-zero delta
    final somePlayerScored = currentMatch.players.any(
      (p) => lastRound.totalForPlayer(p.id) != 0,
    );
    if (!somePlayerScored) return;

    final nextIndex = lastRound.index + 1;
    final newRound = RoundModel(
      index: nextIndex,
      entries: [],
      // The game may have been ended while the countdown was running.
      createdAt: currentMatch.endedAt ?? DateTime.now(),
    );
    _update(context, currentMatch.copyWith(rounds: [...rounds, newRound]));

    // The round can be confirmed before the cheer had time to start.
    if (_cheeringIds.isEmpty) {
      _cheerTimer?.cancel();
      _cheer(lastRound);
    }

    // Auto-lock after round auto-advances
    setState(() {
      _isLocked = true;
    });
  }

  int _badgeDeltaFor(String playerId) {
    if (match.rounds.isEmpty) {
      return 0;
    }

    final RoundModel current = match.rounds.last;
    final bool currentHasChanges = current.entries.any((e) => e.delta != 0);
    if (currentHasChanges) {
      return current.totalForPlayer(playerId);
    }
    if (match.rounds.length >= 2) {
      final round = match.rounds[match.rounds.length - 2];
      return round.totalForPlayer(playerId);
    }
    return 0;
  }

  /// Returns true when the current round's total is non-zero, meaning the
  /// scores are invalid and the lastDelta badge should turn red and flicker.
  /// An ended game has to be resumed before they can be corrected.
  bool get _isRoundInvalid => match.endedAt == null && match.isRoundUnbalanced;

  /// Returns true when scores are valid (sum == 0), at least one player scored,
  /// and the screen is unlocked, meaning the auto-advance countdown is running.
  bool get _isCountingDown {
    if (_isLocked || match.rounds.isEmpty) return false;
    final lastRound = match.rounds.last;
    final hasChanges = lastRound.entries.any((e) => e.delta != 0);
    return hasChanges && lastRound.roundTotal == 0;
  }

  int get _currentRoundIndex =>
      match.rounds.isEmpty ? 1 : match.rounds.last.index;

  int get _currentRoundTotal =>
      match.rounds.isEmpty ? 0 : match.rounds.last.roundTotal;

  bool get _currentRoundHasChanges =>
      match.endedAt == null &&
      match.rounds.isNotEmpty &&
      match.rounds.last.entries.any((e) => e.delta != 0);

  /// The winner to celebrate, from the moment their tile cheers. When tied,
  /// the slogan is from the first of them on the board who has one.
  RoundWinner? get _winner {
    if (_cheeringIds.isEmpty || match.rounds.isEmpty) return null;
    final round = match.rounds.last;
    final winners = [
      for (final player in match.players)
        if (round.topScorerIds.contains(player.id)) player,
    ];
    if (winners.isEmpty) return null;
    final defaultPlayers = context.read<MatchBoardCubit>().state.defaultPlayers;
    return (
      names: winners.length > 2
          ? '${winners.first.name} & ${winners.length - 1} others'
          : winners.map((p) => p.name).join(' & '),
      points: round.totalForPlayer(winners.first.id),
      slogan: winners
          .map((p) => defaultPlayers.sloganOf(p.name))
          .firstWhere((slogan) => slogan.isNotEmpty, orElse: () => ''),
    );
  }

  void _onBalancePillTap() {
    if (!_currentRoundHasChanges) {
      showToast(context, 'Round scores must sum to 0.');
    } else if (_currentRoundTotal != 0) {
      final total = _currentRoundTotal;
      final sign = total > 0 ? '+$total' : '$total';
      final needed = -total;
      final neededSign = needed > 0 ? '+$needed' : '$needed';
      showToast(
        context,
        'Round difference: $sign (need $neededSign to balance).',
      );
    } else {
      showToast(context, 'Round is balanced! Auto-advancing in 5s.');
    }
  }

  Future<void> _resetMatch(BuildContext context) async {
    final confirmed = await ResetMatchDialog.show(context);

    if (confirmed != true || !context.mounted) return;
    // The game may have been ended while the dialog was open.
    if (match.endedAt != null) {
      _showEndedToast(context);
      return;
    }
    _countdownResetTrigger++;
    _stopCheering();
    _update(context, match.copyWith(rounds: []));
  }

  Future<void> _startNewGame(BuildContext context) async {
    // Starting one ends this one.
    if (warnIfUnbalanced(context, match)) return;
    final mode = await NewGameDialog.show(context);
    if (mode == null || !context.mounted) return;

    final cubit = context.read<MatchBoardCubit>();
    switch (mode) {
      case GameMode.zeroSum:
        await cubit.newMatch();
      case GameMode.raceToRacks:
        await cubit.newRaceMatch();
    }
  }

  void _showRoundHistory(BuildContext context) {
    RoundHistorySheet.show(
      context,
      match: match,
      onShowDetails: () => MatchDetailsScreen.open(context, match),
      // An ended game has to be resumed before it can be corrected.
      onEdit: match.endedAt != null
          ? null
          : (edit) =>
                _edit(context, (m) => m.endedAt == null ? edit(m) : m),
    );
  }

  void _openPlayerDialog(BuildContext context, {Player? player}) {
    if (_isLocked && player != null) {
      showToast(context, 'Screen locked');
      _triggerLockFlicker();
      return;
    }
    final ended = match.endedAt != null;
    if (ended && player == null) {
      _showEndedToast(context);
      return;
    }
    PlayerDialog.show(
      context,
      PlayerDialog(
        match: match,
        player: player,
        onSave: (edit) => _edit(context, edit),
        onRemove: player != null && match.canRemove(player.id)
            ? () => _removePlayer(context, player.id)
            : null,
        onTogglePresence: player != null && !ended
            ? (name) => _togglePresence(context, player.id, name)
            : null,
        checkOutBlockedReason: player != null && _isHoldingOpenRound(player.id)
            ? 'Balance this round first'
            : null,
      ),
    );
  }

  void _removePlayer(BuildContext context, String playerId) {
    _edit(
      context,
      (match) => match.canRemove(playerId)
          ? match.copyWith(
              players: match.players.where((p) => p.id != playerId).toList(),
            )
          : match,
    );
  }

  /// True when checking [playerId] out would freeze a score that the
  /// unbalanced round may still need to correct.
  bool _isHoldingOpenRound(String playerId) =>
      _isRoundInvalid && match.rounds.last.totalForPlayer(playerId) != 0;

  void _togglePresence(BuildContext context, String playerId, String name) {
    // The round may have advanced while the dialog was open, so start from the
    // latest match instead of the one the dialog was built with.
    final current = context.read<MatchBoardCubit>().state.currentMatch;
    if (current == null) return;
    final toggled = current.togglePresence(playerId, DateTime.now());
    _update(
      context,
      toggled.copyWith(
        players: [
          for (final p in toggled.players)
            p.id == playerId ? p.copyWith(name: name) : p,
        ],
      ),
    );
  }

  void _showOptions(BuildContext context) {
    OptionsPanel.show(
      context,
      OptionsPanel(
        title: match.gameMode.displayName,
        onAddPlayer: () => _openPlayerDialog(context),
        // It would leave an ended game with no scores.
        onResetMatch: match.endedAt == null ? () => _resetMatch(context) : null,
        onNewGame: () => _startNewGame(context),
        onShowHistory: widget.onOpenHistory,
        onShowLeaderboard: () => LeaderboardScreen.open(context),
        onShowDetails: () => MatchDetailsScreen.open(context, match),
      ),
    );
  }

  Widget _buildPlayerColumn(
    BuildContext context,
    Player player,
    EdgeInsets safeInsets,
  ) {
    return PlayerColumn(
      player: player,
      score: match.scoreFor(player.id),
      lastDelta: _badgeDeltaFor(player.id),
      scoreGroup: _scoreGroup,
      isRoundInvalid: _isRoundInvalid,
      locked: _isLocked,
      cheering: _cheeringIds.contains(player.id),
      safeInsets: safeInsets,
      onTapPlus: () => _changeScore(context, player, 1),
      onTapMinus: () => _changeScore(context, player, -1),
      onSwipeDelta: (delta) => _changeScore(context, player, delta),
      onLongPress: () => _openPlayerDialog(context, player: player),
    );
  }

  /// A row of player tiles. Only tiles touching a screen edge are inset by the
  /// safe area on that edge.
  Widget _buildPlayerRow(
    BuildContext context,
    List<Player> players, {
    bool isTop = true,
    bool isBottom = true,
  }) {
    final safe = MediaQuery.paddingOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, player) in players.indexed)
          Expanded(
            child: _buildPlayerColumn(
              context,
              player,
              EdgeInsets.only(
                left: i == 0 ? safe.left : 0,
                right: i == players.length - 1 ? safe.right : 0,
                top: isTop ? safe.top : 0,
                bottom: isBottom ? safe.bottom : 0,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final players = match.players;
    final size = MediaQuery.sizeOf(context);
    // Too narrow for the pill to fit between the buttons. It goes below them
    // sooner on a tall screen, which has more room there.
    final isNarrow = size.width < (size.height > 500 ? 650 : 520);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: players.length < 4
                ? _buildPlayerRow(context, players)
                : Column(
                    children: [
                      Expanded(
                        child: _buildPlayerRow(
                          context,
                          players.sublist(0, players.length ~/ 2),
                          isBottom: false,
                        ),
                      ),
                      Expanded(
                        child: _buildPlayerRow(
                          context,
                          players.sublist(players.length ~/ 2),
                          isTop: false,
                        ),
                      ),
                    ],
                  ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 8,
                          children: [
                            _circleIconButton(
                              icon: Icons.more_vert,
                              label: 'Options',
                              onTap: () => _showOptions(context),
                            ),
                            RoundButton(
                              roundIndex: _currentRoundIndex,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _showRoundHistory(context);
                              },
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 8,
                          children: [
                            // The result is what matters once a game is over.
                            if (match.endedAt != null)
                              _circleIconButton(
                                icon: Icons.insights_rounded,
                                label: 'Game details',
                                onTap: () =>
                                    MatchDetailsScreen.open(context, match),
                              ),
                            LockButton(
                              isLocked: _isLocked,
                              isCountingDown: _isCountingDown,
                              resetTrigger: _countdownResetTrigger,
                              flickerTrigger: _lockFlickerTrigger,
                              onTap: _toggleLock,
                              onCountdownComplete: _onCountdownComplete,
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (_currentRoundHasChanges && !isNarrow)
                      Padding(
                        // Stay clear of the buttons on both sides.
                        padding: const EdgeInsets.symmetric(horizontal: 170),
                        child: _buildBalancePill(),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_currentRoundHasChanges && isNarrow)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 66,
              left: 8,
              right: 8,
              child: Center(child: _buildBalancePill()),
            ),
          // Error flash overlay — red gradient that fades in/out across the
          // entire screen when the round is invalid. Must be on top so it's
          // visible above the opaque player columns.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _errorFlashAnimation,
                builder: (context, child) {
                  final opacity = _errorFlashAnimation.value;
                  return Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.red.withValues(alpha: opacity * 0.6),
                          Colors.red.withValues(alpha: opacity * 0.3),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBalancePill() {
    return BalancePill(
      roundTotal: _currentRoundTotal,
      hasChanges: _currentRoundHasChanges,
      isCountingDown: _isCountingDown,
      winner: _winner,
      onTap: _onBalancePillTap,
    );
  }

  Widget _circleIconButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    const double size = 40;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}
