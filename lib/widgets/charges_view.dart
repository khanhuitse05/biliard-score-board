import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/bill.dart';
import '../models/charge.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../utils/format.dart';
import 'charge_sheets.dart';
import 'player_label.dart';

const _commonTableRates = [500, 1000, 2000, 4000, 6000, 8000, 10000];
const _commonPointValues = [100, 200, 500, 1000, 2000, 5000, 10000];

/// The bill of a match: table fee, point value, every player's items, and totals.
class ChargesView extends StatelessWidget {
  const ChargesView({
    super.key,
    required this.match,
    required this.bill,
    this.onChange,
  });

  final MatchModel match;
  final Bill bill;

  /// Applies an edit to the latest version of the match. Null shows the bill
  /// without anything to tap, and without prices that are not set.
  final void Function(MatchModel Function(MatchModel match) edit)? onChange;

  bool get _isReadOnly => onChange == null;

  Future<void> _editRate(BuildContext context) async {
    final rate = await showPriceSheet(
      context,
      title: 'Table Fee',
      price: match.tableRate,
      common: _commonTableRates,
    );
    if (rate != null) onChange!((m) => m.copyWith(tableRate: rate));
  }

  Future<void> _editPointValue(BuildContext context) async {
    final value = await showPriceSheet(
      context,
      title: 'Value of one point',
      price: match.pointValue,
      common: _commonPointValues,
    );
    if (value != null) onChange!((m) => m.copyWith(pointValue: value));
  }

  Future<void> _editCharge(
    BuildContext context,
    Player player, [
    Charge? charge,
  ]) async {
    final result = await showChargeSheet(
      context,
      playerName: player.name,
      charge: charge,
    );
    switch (result) {
      case null:
        return;
      case ChargeSaved(:final label, :final amount):
        final saved = Charge(
          id: charge?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
          playerId: player.id,
          label: label,
          amount: amount,
        );
        onChange!((m) => m.withCharge(saved));
      case ChargeRemoved():
        onChange!((m) => m.withoutCharge(charge!.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final divider = Divider(
      height: 24,
      color: Colors.white.withValues(alpha: 0.08),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_isReadOnly || match.tableRate > 0) ...[
          _buildTableFee(context),
          divider,
        ],
        if (!_isReadOnly || match.pointValue > 0) ...[
          _buildPointValue(context),
          divider,
        ],
        for (final player in bill.players) ...[
          _buildPlayer(context, player),
          divider,
        ],
        Row(
          children: [
            const Expanded(
              child: Text(
                'Total',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            Text(
              formatMoney(bill.total),
              style: const TextStyle(color: Colors.white, fontSize: 22),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTableFee(BuildContext context) {
    final hasRate = match.tableRate > 0;
    return _PriceRow(
      title: 'Table fee',
      note: hasRate
          ? '${formatPlayTime(bill.duration)} × '
                '${formatMoney(match.tableRate)}/h, split by time played'
          : 'Set the price per hour to include it',
      value: hasRate ? formatMoney(bill.tableFee) : null,
      editTooltip: 'Edit price per hour',
      onEdit: _isReadOnly ? null : () => _editRate(context),
    );
  }

  Widget _buildPointValue(BuildContext context) {
    final hasValue = match.pointValue > 0;
    final unbalanced = hasValue && !bill.pointsBalanced;
    return _PriceRow(
      title: 'Points',
      note: unbalanced
          ? 'Scores do not add up to 0 yet, so amounts may change'
          : hasValue
          ? 'Losers pay winners for each point'
          : 'Points are not played for money',
      isWarning: unbalanced,
      value: hasValue ? '${formatMoney(match.pointValue)}/point' : null,
      editTooltip: 'Edit point value',
      onEdit: _isReadOnly ? null : () => _editPointValue(context),
    );
  }

  Widget _buildPlayer(BuildContext context, PlayerBill entry) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(child: PlayerLabel(player: entry.player, fontSize: 15)),
            Text(
              formatMoneyDelta(-entry.total),
              semanticsLabel: entry.total < 0
                  ? 'Gets ${formatMoney(-entry.total)}'
                  : 'Pays ${formatMoney(entry.total)}',
              style: TextStyle(
                color: switch (entry.total) {
                  < 0 => const Color(0xFF69F0AE),
                  > 0 => const Color(0xFFFF6B6B),
                  _ => Colors.white,
                },
                fontSize: 16,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (match.tableRate > 0)
              _InfoPill(
                'Table ${formatPlayTime(entry.playTime)}  '
                '${formatMoney(entry.tableShare)}',
              ),
            if (match.pointValue > 0)
              _InfoPill(
                'Points ${formatDelta(entry.score)}  '
                '${formatMoneyDelta(-entry.pointsCost)}',
              ),
            for (final charge in entry.charges)
              if (_isReadOnly)
                _InfoPill('${charge.label}  ${formatMoney(charge.amount)}')
              else
                ActionChip(
                  tooltip: 'Edit',
                  label: Text('${charge.label}  ${formatMoney(charge.amount)}'),
                  onPressed: () => _editCharge(context, entry.player, charge),
                ),
            if (!_isReadOnly)
              ActionChip(
                label: const Icon(Icons.add_rounded, size: 20),
                tooltip: 'Add a charge for ${entry.player.name}',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _editCharge(context, entry.player);
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// An amount worked out from the match. Unlike the item pills it has no
/// outline, since it cannot be tapped.
class _InfoPill extends StatelessWidget {
  const _InfoPill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Chip(label: Text(text), side: BorderSide.none);
}

/// A price that applies to the whole match, with a way to change it.
class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.title,
    required this.note,
    required this.value,
    required this.editTooltip,
    required this.onEdit,
    this.isWarning = false,
  });

  final String title;
  final String note;

  /// Null when no price is set.
  final String? value;
  final String editTooltip;

  /// Null hides the edit button.
  final VoidCallback? onEdit;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              Text(
                note,
                style: TextStyle(
                  color: isWarning ? const Color(0xFFFFD54F) : Colors.white70,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (value != null) ...[
          Text(
            value!,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          if (onEdit != null)
            IconButton(
              tooltip: editTooltip,
              icon: const Icon(Icons.edit_rounded, size: 20),
              onPressed: onEdit,
            ),
        ] else if (onEdit != null)
          FilledButton.tonal(onPressed: onEdit, child: const Text('Set price')),
      ],
    );
  }
}
