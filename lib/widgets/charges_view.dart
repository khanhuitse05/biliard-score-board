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

/// The bill of a match: one line per player, with what they gain or owe from
/// the table, the points and any extras.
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
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 560;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, isWide: isWide),
            for (final entry in bill.players) ...[
              Divider(height: 1, color: colors.outlineVariant),
              _buildPlayer(context, entry, isWide: isWide),
            ],
            Divider(height: 1, color: colors.outline),
            _buildTotal(isWide: isWide),
            if (match.pointValue > 0 && !bill.pointsBalanced)
              const Text(
                'Scores do not add up to 0 yet, so amounts may change',
                style: TextStyle(color: Color(0xFF8A5A00), fontSize: 12),
              ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, {required bool isWide}) {
    final style = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 12,
    );
    return _BillRow(
      name: const SizedBox.shrink(),
      table: _PriceHeader(
        title: 'Table',
        price: match.tableRate > 0 ? formatMoney(bill.tableFee) : null,
        editTooltip: 'Edit price per hour',
        onEdit: _isReadOnly ? null : () => _editRate(context),
      ),
      points: _PriceHeader(
        title: 'Points',
        price: match.pointValue > 0
            ? '${formatMoney(match.pointValue)}/point'
            : null,
        editTooltip: 'Edit point value',
        onEdit: _isReadOnly ? null : () => _editPointValue(context),
      ),
      extras: isWide ? Text('Extras', style: style) : null,
      result: Text('Result', style: style),
    );
  }

  Widget _buildPlayer(
    BuildContext context,
    PlayerBill entry, {
    required bool isWide,
  }) {
    final colors = Theme.of(context).colorScheme;
    final extras = _buildExtras(context, entry);
    final row = _BillRow(
      name: PlayerLabel(player: entry.player, fontSize: 16),
      table: _Amount(
        money: match.tableRate > 0 ? formatMoneyDelta(-entry.tableShare) : null,
        source: formatPlayTime(entry.playTime),
      ),
      points: _Amount(
        money: match.pointValue > 0
            ? formatMoneyDelta(-entry.pointsCost)
            : null,
        source: formatDelta(entry.score),
      ),
      extras: isWide ? extras : null,
      result: Text(
        formatMoneyDelta(-entry.total),
        semanticsLabel: entry.total < 0
            ? 'Gets ${formatMoney(-entry.total)}'
            : 'Pays ${formatMoney(entry.total)}',
        style: TextStyle(
          color: switch (entry.total) {
            < 0 => const Color(0xFF1B6E33),
            > 0 => colors.error,
            _ => colors.onSurface,
          },
          fontSize: 18,
        ),
      ),
    );
    if (isWide || (_isReadOnly && entry.charges.isEmpty)) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        row,
        extras,
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildExtras(BuildContext context, PlayerBill entry) {
    String textOf(Charge charge) =>
        '${charge.label}  ${formatMoneyDelta(-charge.amount)}';
    final charges = Wrap(
      alignment: WrapAlignment.end,
      spacing: _isReadOnly ? 24 : 6,
      runSpacing: _isReadOnly ? 2 : 0,
      children: [
        for (final charge in entry.charges)
          if (_isReadOnly)
            Text(textOf(charge), style: const TextStyle(fontSize: 13))
          else
            _ChargePill(
              text: textOf(charge),
              onTap: () => _editCharge(context, entry.player, charge),
            ),
      ],
    );
    if (_isReadOnly) return charges;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: charges,
          ),
        ),
        IconButton(
          tooltip: 'Add a charge for ${entry.player.name}',
          color: Theme.of(context).colorScheme.primary,
          icon: const Icon(Icons.add_rounded, size: 22),
          onPressed: () {
            HapticFeedback.selectionClick();
            _editCharge(context, entry.player);
          },
        ),
      ],
    );
  }

  Widget _buildTotal({required bool isWide}) {
    final extras = bill.total - bill.tableFee;
    Text? amount(int cents) => cents == 0
        ? null
        : Text(formatMoney(cents), style: const TextStyle(fontSize: 14));
    return _BillRow(
      name: const Text('Total', style: TextStyle(fontSize: 16)),
      table: amount(bill.tableFee),
      extras: isWide ? amount(extras) ?? const SizedBox.shrink() : null,
      result: Text(
        formatMoney(bill.total),
        style: const TextStyle(fontSize: 20),
      ),
    );
  }
}

/// One line of the bill, with the columns shared by every line.
class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.name,
    required this.result,
    this.table,
    this.points,
    this.extras,
  });

  final Widget name;
  final Widget? table;
  final Widget? points;

  /// Null leaves the column out, for narrow screens.
  final Widget? extras;
  final Widget result;

  @override
  Widget build(BuildContext context) {
    Widget cell(int flex, Widget? child) => Expanded(
      flex: flex,
      child: Align(alignment: Alignment.centerRight, child: child),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        spacing: 8,
        children: [
          Expanded(flex: 20, child: name),
          cell(18, table),
          cell(20, points),
          if (extras != null) cell(32, extras),
          // Scales down, since a cut off amount would be a wrong amount.
          cell(22, FittedBox(fit: BoxFit.scaleDown, child: result)),
        ],
      ),
    );
  }
}

/// A charge that can be tapped to edit it. Smaller than a chip can be, so the
/// space above and below the outline is part of what can be tapped.
class _ChargePill extends StatelessWidget {
  const _ChargePill({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Edit',
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                text,
                style: TextStyle(color: colors.onSurface, fontSize: 11),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Money, with the time or points it comes from underneath.
class _Amount extends StatelessWidget {
  const _Amount({required this.money, required this.source});

  /// Null when no price is set, which leaves only [source].
  final String? money;
  final String source;

  @override
  Widget build(BuildContext context) {
    if (money == null) return Text(source, style: const TextStyle(fontSize: 14));
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(money!, style: const TextStyle(fontSize: 14)),
          Text(
            source,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// A column title with the table fee or point value, and a way to change the
/// price behind it.
class _PriceHeader extends StatelessWidget {
  const _PriceHeader({
    required this.title,
    required this.price,
    required this.editTooltip,
    required this.onEdit,
  });

  final String title;

  /// Null when no price is set.
  final String? price;
  final String editTooltip;

  /// Null shows the price without a way to change it.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final priceColor = onEdit == null ? colors.onSurface : colors.primary;
    final content = FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            title,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          if (price != null || onEdit != null)
            Row(
              spacing: 4,
              children: [
                Text(
                  price ?? 'Set price',
                  style: TextStyle(color: priceColor, fontSize: 13),
                ),
                if (onEdit != null)
                  Icon(Icons.edit_rounded, size: 14, color: priceColor),
              ],
            ),
        ],
      ),
    );
    if (onEdit == null) return content;
    return Tooltip(
      message: editTooltip,
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            HapticFeedback.selectionClick();
            onEdit!();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.centerRight,
            child: content,
          ),
        ),
      ),
    );
  }
}
