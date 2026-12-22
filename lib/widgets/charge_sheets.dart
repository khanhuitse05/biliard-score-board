import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/charge.dart';
import '../utils/format.dart';

const _labels = ['Drinks', 'Snacks', 'Meal', 'Other'];
const _chargeSteps = [100, 500, 1000, 2000, 5000];

/// What the user decided in the charge sheet.
sealed class ChargeResult {}

class ChargeSaved extends ChargeResult {
  ChargeSaved(this.label, this.amount);

  final String label;
  final int amount;
}

class ChargeRemoved extends ChargeResult {}

/// Adds a charge for a player, or edits [charge]. Resolves to null when
/// dismissed.
Future<ChargeResult?> showChargeSheet(
  BuildContext context, {
  required String playerName,
  Charge? charge,
}) {
  return showModalBottomSheet<ChargeResult>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ChargeSheet(playerName: playerName, charge: charge),
  );
}

/// Asks for a price in cents, with [common] ones to pick from. Zero is a valid
/// answer. Resolves to null when dismissed.
Future<int?> showPriceSheet(
  BuildContext context, {
  required String title,
  required int price,
  required List<int> common,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PriceSheet(title: title, price: price, common: common),
  );
}

class _ChargeSheet extends StatefulWidget {
  const _ChargeSheet({required this.playerName, this.charge});

  final String playerName;
  final Charge? charge;

  @override
  State<_ChargeSheet> createState() => _ChargeSheetState();
}

class _ChargeSheetState extends State<_ChargeSheet> {
  late final _label = TextEditingController(
    text: widget.charge?.label ?? _labels.first,
  );
  late final _amount = _amountController(widget.charge?.amount ?? 0);

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final label = _label.text.trim();
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(
      ChargeSaved(label.isEmpty ? _labels.last : label, _parse(_amount.text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.charge != null;
    return ValueListenableBuilder(
      valueListenable: _amount,
      builder: (context, value, _) => _SheetFrame(
        title: '${isEdit ? 'Edit charge' : 'Add charge'} · ${widget.playerName}',
        onRemove: isEdit
            ? () => Navigator.of(context).pop(ChargeRemoved())
            : null,
        saveLabel: isEdit ? 'Save' : 'Add',
        onSave: _parse(value.text) > 0 ? _save : null,
        children: [
          TextField(
            controller: _label,
            maxLength: 24,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'What for',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          _Chips(
            children: [
              for (final label in _labels)
                ActionChip(
                  label: Text(label),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _label.text = label;
                  },
                ),
            ],
          ),
          _AmountField(controller: _amount, label: 'Amount'),
          _Chips(
            children: [
              for (final step in _chargeSteps)
                ActionChip(
                  label: Text('+${formatMoney(step)}'),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _setAmount(_amount, _parse(_amount.text) + step);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PriceSheet extends StatefulWidget {
  const _PriceSheet({
    required this.title,
    required this.price,
    required this.common,
  });

  final String title;
  final int price;
  final List<int> common;

  @override
  State<_PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends State<_PriceSheet> {
  late final _price = _amountController(widget.price);

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: widget.title,
      saveLabel: 'Save',
      onSave: () {
        HapticFeedback.selectionClick();
        Navigator.of(context).pop(_parse(_price.text));
      },
      children: [
        _AmountField(controller: _price, label: 'Amount'),
        _Chips(
          children: [
            for (final price in widget.common)
              ActionChip(
                label: Text(formatMoney(price)),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _setAmount(_price, price);
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.saveLabel,
    required this.onSave,
    required this.children,
    this.onRemove,
  });

  final String title;
  final String saveLabel;
  final VoidCallback? onSave;
  final VoidCallback? onRemove;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        12 + math.max(media.viewInsets.bottom, media.padding.bottom),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ...children,
            Row(
              spacing: 12,
              children: [
                if (onRemove != null)
                  TextButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      onRemove!();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                    ),
                    child: const Text('Remove'),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(onPressed: onSave, child: Text(saveLabel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: children);
}

class _AmountField extends StatelessWidget {
  const _AmountField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_AmountFormatter()],
      decoration: InputDecoration(
        labelText: label,
        hintText: '0',
        prefixText: '\$',
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'Clear',
          icon: const Icon(Icons.backspace_outlined, size: 20),
          onPressed: controller.clear,
        ),
      ),
    );
  }
}

/// Allows dollars with up to two decimals, typed with a point or a comma.
class _AmountFormatter extends TextInputFormatter {
  static final _valid = RegExp(r'^\d{0,6}([.,]\d{0,2})?$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => _valid.hasMatch(newValue.text) ? newValue : oldValue;
}

TextEditingController _amountController(int cents) =>
    TextEditingController.fromValue(_valueFor(cents));

void _setAmount(TextEditingController controller, int cents) =>
    controller.value = _valueFor(math.min(cents, 99999999));

TextEditingValue _valueFor(int cents) {
  final text = switch (cents) {
    0 => '',
    _ when cents % 100 == 0 => '${cents ~/ 100}',
    _ => (cents / 100).toStringAsFixed(2),
  };
  return TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

/// The typed amount in cents, or 0 when there is none.
int _parse(String text) =>
    ((double.tryParse(text.replaceAll(',', '.')) ?? 0) * 100).round();
