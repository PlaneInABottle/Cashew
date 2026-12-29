import 'dart:async';

import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/foreignExpense.dart';
import 'package:budget/struct/moneyFormat.dart';
import 'package:budget/struct/settings.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const Key _sectionCardKey = Key('fx-section-card');
const Key _sectionExpandKey = Key('fx-expand-button');
const Key _addActionKey = Key('fx-add-action');
const Key _editorKey = Key('fx-editor');
const Key _editorCloseKey = Key('fx-close');
const Key _currencySelectorKey = Key('fx-currency-selector');
const Key _currencySelectedTextKey = Key('fx-selected-currency');
const Key _originalFieldKey = Key('fx-original-field');
const Key _bankFieldKey = Key('fx-bank-field');
const Key _useEstimateKey = Key('fx-use-estimate');
const Key _useInitialAmountKey = Key('fx-use-initial-amount');
const Key _changeOriginalCheckboxKey = Key('fx-change-original-checkbox');
const Key _applyKey = Key('fx-apply');
const Key _removeKey = Key('fx-remove');
const Key _previewKey = Key('fx-preview');
const Key _detailExpandedKey = Key('fx-detail-expanded');
const Key _currencyPickerKey = Key('fx-currency-picker');
const Key _currencySearchKey = Key('fx-currency-search');
const Key _cardEnterBankKey = Key('fx-card-enter-bank');

Future<void>? _currencyLoadFuture;

Future<void> _ensureCurrenciesLoaded() async {
  if (currenciesJSON.isNotEmpty) return;
  _currencyLoadFuture ??= () async {
    try {
      await loadCurrencyJSON();
    } catch (_) {
      // The picker still works with uppercase codes if the asset is unavailable.
    } finally {
      _currencyLoadFuture = null;
    }
  }();
  await _currencyLoadFuture;
}

String _normalizeCurrency(String currency) {
  final lower = currency.trim().toLowerCase();
  return currentCurrencyCode(lower) ?? lower;
}

String _localeCode(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

String _currencyName(String currency) {
  final info = currenciesJSON[_normalizeCurrency(currency)];
  if (info is! Map) return '';
  final name = info['Currency']?.toString().trim();
  if (name != null && name.isNotEmpty) return name;
  return info['CountryName']?.toString().trim() ?? '';
}

String _formatMoneyWithCode(
  BuildContext context,
  double amount,
  String currency,
  int decimals,
) {
  return convertForeignAmountToMoney(
    amount,
    currencyKey: currency,
    decimals: decimals,
    localeOverride: _localeCode(context),
  );
}

String _formatNumber(
  BuildContext context,
  double value, {
  int minFraction = 2,
  int maxFraction = 2,
}) {
  final formatter = NumberFormat.decimalPattern(_localeCode(context))
    ..minimumFractionDigits = minFraction
    ..maximumFractionDigits = maxFraction;
  return formatter.format(value);
}

String _formatDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(_localeCode(context)).format(date);

String _formatStoredDate(BuildContext context, String date) {
  final parsed = DateTime.tryParse(date);
  return parsed == null ? date : _formatDate(context, parsed);
}

String? _expenseRateDate(ForeignExpense expense) {
  final date = expense.rateDate?.trim();
  return date != null && date.isNotEmpty ? date : null;
}

String _rateLine(
  BuildContext context,
  String foreignCurrency,
  double rate,
  String walletCurrency,
) {
  final rateText = _formatNumber(context, rate, minFraction: 2, maxFraction: 6);
  return '1 ${foreignCurrency.toUpperCase()} = $rateText '
      '${walletCurrency.toUpperCase()}';
}

String _decimalSeparator(BuildContext context) {
  try {
    return NumberFormat.decimalPattern(_localeCode(context))
        .symbols
        .DECIMAL_SEP;
  } catch (_) {
    return '.';
  }
}

String _editableAmountText(double value, String decimalSeparator) {
  var raw = value.toString();
  if (raw.contains('e') || raw.contains('E')) {
    raw = value.toStringAsFixed(8);
  }
  if (raw.endsWith('.0')) {
    raw = raw.substring(0, raw.length - 2);
  }
  return raw.replaceAll('.', decimalSeparator);
}

class _ParsedAmount {
  const _ParsedAmount(this.value, this.fractionDigits);

  final double value;
  final int fractionDigits;
}

bool _validGroupedInteger(String text, String groupingChar) {
  if (text.isEmpty) return false;
  if (!text.contains(groupingChar)) {
    return RegExp(r'^[0-9]+$').hasMatch(text);
  }
  final parts = text.split(groupingChar);
  if (parts.length < 2) return false;
  if (parts.first.isEmpty || parts.first.length > 3) return false;
  if (!RegExp(r'^[0-9]+$').hasMatch(parts.first)) return false;
  for (var i = 1; i < parts.length; i++) {
    if (parts[i].length != 3 || !RegExp(r'^[0-9]+$').hasMatch(parts[i])) {
      return false;
    }
  }
  return true;
}

/// Accepts Turkish comma and dot decimal input, including well-formed grouped
/// values such as 1.234,56 or 1,234.56. Malformed grouping is rejected instead
/// of dropping separators, and returns only finite positive magnitudes.
_ParsedAmount? _parsePositiveAmountDetailed(String input) {
  final text = input.trim().replaceAll('\u00A0', '').replaceAll(' ', '');
  if (text.isEmpty) return null;
  if (!RegExp(r'^[0-9.,]+$').hasMatch(text)) return null;
  if (!RegExp(r'[0-9]').hasMatch(text)) return null;

  final commaCount = ','.allMatches(text).length;
  final dotCount = '.'.allMatches(text).length;
  String integerPart;
  String fractionPart = '';

  if (commaCount > 0 && dotCount > 0) {
    final lastComma = text.lastIndexOf(',');
    final lastDot = text.lastIndexOf('.');
    final decimalChar = lastComma > lastDot ? ',' : '.';
    final groupingChar = decimalChar == ',' ? '.' : ',';
    if (decimalChar.allMatches(text).length != 1) return null;
    final decimalIndex = text.lastIndexOf(decimalChar);
    if (text.lastIndexOf(groupingChar) > decimalIndex) return null;
    final integerRaw = text.substring(0, decimalIndex);
    final fractionRaw = text.substring(decimalIndex + 1);
    if (!_validGroupedInteger(integerRaw, groupingChar)) return null;
    if (fractionRaw.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(fractionRaw)) {
      return null;
    }
    integerPart = integerRaw.replaceAll(groupingChar, '');
    fractionPart = fractionRaw;
  } else {
    final separatorCount = commaCount + dotCount;
    if (separatorCount == 0) {
      if (!RegExp(r'^[0-9]+$').hasMatch(text)) return null;
      integerPart = text;
    } else {
      final separator = commaCount > 0 ? ',' : '.';
      if (separatorCount > 1) {
        if (!_validGroupedInteger(text, separator)) return null;
        integerPart = text.replaceAll(separator, '');
      } else {
        final decimalIndex = text.indexOf(separator);
        final integerRaw = text.substring(0, decimalIndex);
        final fractionRaw = text.substring(decimalIndex + 1);
        if (fractionRaw.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(fractionRaw)) {
          return null;
        }
        if (integerRaw.isEmpty) {
          integerPart = '0';
        } else {
          if (!RegExp(r'^[0-9]+$').hasMatch(integerRaw)) return null;
          integerPart = integerRaw;
        }
        fractionPart = fractionRaw;
      }
    }
  }

  final normalized =
      fractionPart.isEmpty ? integerPart : '$integerPart.$fractionPart';
  final value = double.tryParse(normalized);
  if (value == null || !value.isFinite || value <= 0 || value > 999999999999) {
    return null;
  }
  var significantFraction = fractionPart;
  while (significantFraction.endsWith('0')) {
    significantFraction =
        significantFraction.substring(0, significantFraction.length - 1);
  }
  return _ParsedAmount(value, significantFraction.length);
}

double? _parsePositiveAmount(String input) =>
    _parsePositiveAmountDetailed(input)?.value;

Color _extraColor(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFFF8A80)
      : const Color(0xFFC62828);
}

Color _savingsColor(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF81C784)
      : const Color(0xFF2E7D32);
}

class _FxEditorResult {
  const _FxEditorResult(this.expense);

  final ForeignExpense? expense;
}

/// Opens the cancellable foreign expense editor and reports an accepted value
/// after the modal has closed. Cancelling never calls [onChanged]; removing
/// reports null.
Future<void> showForeignExpenseEditor(
  BuildContext context, {
  required String walletCurrency,
  required int decimals,
  required double? initialAmount,
  required ForeignExpense? expense,
  required ValueChanged<ForeignExpense?> onChanged,
}) async {
  final closed = Completer<void>();
  final result = await showModalBottomSheet<_FxEditorResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) => _ModalLifecycle(
      onDisposed: () {
        if (!closed.isCompleted) closed.complete();
      },
      child: _ForeignExpenseEditor(
        walletCurrency: walletCurrency,
        decimals: decimals,
        initialAmount: initialAmount,
        expense: expense,
      ),
    ),
  );
  if (!closed.isCompleted) {
    await closed.future;
  }
  if (result != null) {
    onChanged(result.expense);
  }
}

class _ModalLifecycle extends StatefulWidget {
  const _ModalLifecycle({required this.onDisposed, required this.child});

  final VoidCallback onDisposed;
  final Widget child;

  @override
  State<_ModalLifecycle> createState() => _ModalLifecycleState();
}

class _ModalLifecycleState extends State<_ModalLifecycle> {
  @override
  void dispose() {
    widget.onDisposed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Compact summary of a foreign currency expense with an expandable breakdown.
/// Tapping the card opens the editor for that expense.
class ForeignExpenseSection extends StatefulWidget {
  const ForeignExpenseSection({
    super.key,
    required this.walletCurrency,
    required this.decimals,
    required this.initialAmount,
    required this.expense,
    required this.onChanged,
  });

  final String walletCurrency;
  final int decimals;
  final double? initialAmount;
  final ForeignExpense? expense;
  final ValueChanged<ForeignExpense?> onChanged;

  @override
  State<ForeignExpenseSection> createState() => _ForeignExpenseSectionState();
}

class _ForeignExpenseSectionState extends State<ForeignExpenseSection> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    if (currenciesJSON.isEmpty) {
      _ensureCurrenciesLoaded().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(covariant ForeignExpenseSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expense == null && _expanded) {
      _expanded = false;
    }
  }

  Future<void> _openEditor() async {
    await showForeignExpenseEditor(
      context,
      walletCurrency: widget.walletCurrency,
      decimals: widget.decimals,
      initialAmount: widget.initialAmount,
      expense: widget.expense,
      onChanged: widget.onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final expense = widget.expense;
    if (expense == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: _addActionKey,
          onPressed: _openEditor,
          icon: const Icon(Icons.currency_exchange, size: 18),
          label: Text('fx-action'.tr()),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.primary,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            minimumSize: const Size(0, 38),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            textStyle: Theme.of(context).textTheme.labelLarge,
          ),
        ),
      );
    }

    return _ForeignExpenseCard(
      expense: expense,
      walletCurrency: widget.walletCurrency,
      decimals: widget.decimals,
      expanded: _expanded,
      onTap: _openEditor,
      onToggleExpanded: () => setState(() => _expanded = !_expanded),
    );
  }
}

class _ForeignExpenseCard extends StatelessWidget {
  const _ForeignExpenseCard({
    required this.expense,
    required this.walletCurrency,
    required this.decimals,
    required this.expanded,
    required this.onTap,
    required this.onToggleExpanded,
  });

  final ForeignExpense expense;
  final String walletCurrency;
  final int decimals;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final wallet = expense.walletCurrency;
    final originalText = _formatMoneyWithCode(
      context,
      expense.foreignAmount,
      expense.foreignCurrency,
      foreignAmountDisplayDecimals(expense.foreignAmount, decimals),
    );
    final currencyName = _currencyName(expense.foreignCurrency);
    final walletLabel = expense.confirmed
        ? 'fx-confirmed-wallet'.tr()
        : 'fx-estimated-wallet'.tr();
    final walletText = _formatMoneyWithCode(
      context,
      expense.walletAmount,
      wallet,
      decimals,
    );
    final rate = expense.confirmed ? expense.bankRate : expense.rate;
    final rateDate = _expenseRateDate(expense);

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: _sectionCardKey,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.currency_exchange,
                      size: 19,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          originalText,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          currencyName.isEmpty
                              ? expense.foreignCurrency.toUpperCase()
                              : '${expense.foreignCurrency.toUpperCase()} · $currencyName',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: _sectionExpandKey,
                    onPressed: onToggleExpanded,
                    tooltip: expanded ? 'fx-collapse'.tr() : 'fx-expand'.tr(),
                    icon: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                    ),
                    color: scheme.onSurfaceVariant,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    padding: const EdgeInsets.all(6),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _StatusBadge(confirmed: expense.confirmed),
                        _LabelValue(label: walletLabel, value: walletText),
                      ],
                    ),
                    if (!expense.confirmed) ...[
                      const SizedBox(height: 8),
                      Tooltip(
                        message: 'fx-enter-bank'.tr(),
                        excludeFromSemantics: true,
                        child: Semantics(
                          button: true,
                          label: 'fx-enter-bank'.tr(),
                          child: TextButton.icon(
                            key: _cardEnterBankKey,
                            onPressed: onTap,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: Text('fx-enter-bank'.tr()),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              minimumSize: const Size(0, 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (rate != null) ...[
                      const SizedBox(height: 6),
                      _LabelValue(
                        label: expense.confirmed
                            ? 'fx-bank-rate'.tr()
                            : 'fx-market-rate'.tr(),
                        value: _rateLine(
                          context,
                          expense.foreignCurrency,
                          rate,
                          wallet,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    if (rateDate != null)
                      _LabelValue(
                        label: 'fx-reference-date'.tr(),
                        value: _formatStoredDate(context, rateDate),
                      )
                    else
                      _LabelValue(
                        label: 'fx-captured'.tr(),
                        value: _formatDate(context, expense.capturedAt),
                      ),
                    if (expense.confirmed && !expanded) ...[
                      const SizedBox(height: 8),
                      _MarketDifferenceView(
                        expense: expense,
                        walletCurrency: wallet,
                        decimals: decimals,
                      ),
                    ] else if (!expense.confirmed &&
                        expense.quoteAmount == null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'fx-no-estimate'.tr(),
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (expanded) ...[
                      const SizedBox(height: 10),
                      Divider(height: 1, color: scheme.outlineVariant),
                      const SizedBox(height: 10),
                      _ExpandedDetail(
                        key: _detailExpandedKey,
                        expense: expense,
                        walletCurrency: wallet,
                        decimals: decimals,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpandedDetail extends StatelessWidget {
  const _ExpandedDetail({
    super.key,
    required this.expense,
    required this.walletCurrency,
    required this.decimals,
  });

  final ForeignExpense expense;
  final String walletCurrency;
  final int decimals;

  @override
  Widget build(BuildContext context) {
    final wallet = walletCurrency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _DetailRow(
          label: 'fx-original'.tr(),
          value: _formatMoneyWithCode(
            context,
            expense.foreignAmount,
            expense.foreignCurrency,
            foreignAmountDisplayDecimals(expense.foreignAmount, decimals),
          ),
        ),
        if (expense.quoteAmount != null)
          _DetailRow(
            label: 'fx-estimated-wallet'.tr(),
            value: _formatMoneyWithCode(
              context,
              expense.quoteAmount!,
              wallet,
              decimals,
            ),
          ),
        if (expense.confirmed)
          _DetailRow(
            label: 'fx-confirmed-wallet'.tr(),
            value: _formatMoneyWithCode(
              context,
              expense.walletAmount,
              wallet,
              decimals,
            ),
          ),
        if (expense.rate != null)
          _DetailRow(
            label: 'fx-market-rate'.tr(),
            value: _rateLine(
              context,
              expense.foreignCurrency,
              expense.rate!,
              wallet,
            ),
          ),
        if (expense.confirmed && expense.bankRate != null)
          _DetailRow(
            label: 'fx-bank-rate'.tr(),
            value: _rateLine(
              context,
              expense.foreignCurrency,
              expense.bankRate!,
              wallet,
            ),
          ),
        if (_expenseRateDate(expense) != null)
          _DetailRow(
            label: 'fx-reference-date'.tr(),
            value: _formatStoredDate(context, _expenseRateDate(expense)!),
          ),
        _DetailRow(
          label: 'fx-captured'.tr(),
          value: _formatDate(context, expense.capturedAt),
        ),
        if (expense.confirmedAt != null)
          _DetailRow(
            label: 'fx-confirmed-on'.tr(),
            value: _formatDate(context, expense.confirmedAt!),
          ),
        if (expense.confirmed)
          _DetailRow(
            label: 'fx-market-difference'.tr(),
            valueWidget: _MarketDifferenceView(
              expense: expense,
              walletCurrency: wallet,
              decimals: decimals,
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    this.value,
    this.valueWidget,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: valueWidget ??
                Text(
                  value ?? '',
                  textAlign: TextAlign.end,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.confirmed});

  final bool confirmed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background =
        confirmed ? scheme.primaryContainer : scheme.secondaryContainer;
    final foreground =
        confirmed ? scheme.onPrimaryContainer : scheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            confirmed ? Icons.check_circle : Icons.auto_awesome,
            size: 13,
            color: foreground,
          ),
          const SizedBox(width: 4),
          Text(
            confirmed ? 'fx-confirmed'.tr() : 'fx-estimate'.tr(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class _LabelValue extends StatelessWidget {
  const _LabelValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final scheme = theme.colorScheme;
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$label:',
          style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        Text(
          value,
          style: textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _MarketDifferenceView extends StatelessWidget {
  const _MarketDifferenceView({
    required this.expense,
    required this.walletCurrency,
    required this.decimals,
    this.showCaption = false,
  });

  final ForeignExpense expense;
  final String walletCurrency;
  final int decimals;
  final bool showCaption;

  @override
  Widget build(BuildContext context) {
    if (!expense.confirmed) return const SizedBox.shrink();
    final difference = expense.difference;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    if (difference == null) {
      return Text(
        'fx-no-estimate'.tr(),
        style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    final digits = decimals.clamp(0, 20);
    final rounded = double.parse(difference.toStringAsFixed(digits));
    final isExtra = rounded > 0;
    final isSavings = rounded < 0;
    final color = isExtra
        ? _extraColor(context)
        : isSavings
            ? _savingsColor(context)
            : scheme.onSurfaceVariant;
    final icon = isExtra
        ? Icons.arrow_upward
        : isSavings
            ? Icons.arrow_downward
            : Icons.check_circle_outline;
    final label = isExtra
        ? 'fx-extra'.tr()
        : isSavings
            ? 'fx-savings'.tr()
            : 'fx-same-as-estimate'.tr();
    final sign = isExtra ? '+' : (isSavings ? '-' : '');
    final amountText = rounded == 0
        ? _formatMoneyWithCode(context, 0, walletCurrency, decimals)
        : '$sign${_formatMoneyWithCode(context, rounded.abs(), walletCurrency, decimals)}';
    final percentValue =
        rounded == 0 ? 0.0 : (expense.differencePercent ?? 0).abs();
    final percentText =
        '$sign${_formatNumber(context, percentValue, minFraction: 2, maxFraction: 2)}%';

    return Wrap(
      spacing: 5,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showCaption)
          Text(
            '${'fx-market-difference'.tr()}:',
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        Icon(icon, size: 15, color: color, semanticLabel: label),
        Text(
          amountText,
          style: textTheme.labelLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          '($percentText)',
          style: textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({
    super.key,
    required this.icon,
    required this.child,
    this.useTertiary = false,
  });

  final IconData icon;
  final Widget child;
  final bool useTertiary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background =
        useTertiary ? scheme.tertiaryContainer : scheme.secondaryContainer;
    final foreground =
        useTertiary ? scheme.onTertiaryContainer : scheme.onSecondaryContainer;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: DefaultTextStyle.merge(
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: foreground,
                  ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _ForeignExpenseEditor extends StatefulWidget {
  const _ForeignExpenseEditor({
    required this.walletCurrency,
    required this.decimals,
    required this.initialAmount,
    required this.expense,
  });

  final String walletCurrency;
  final int decimals;
  final double? initialAmount;
  final ForeignExpense? expense;

  @override
  State<_ForeignExpenseEditor> createState() => _ForeignExpenseEditorState();
}

class _ForeignExpenseEditorState extends State<_ForeignExpenseEditor> {
  final TextEditingController _originalController = TextEditingController();
  final TextEditingController _bankController = TextEditingController();
  final FocusNode _originalFocus = FocusNode();
  final FocusNode _bankFocus = FocusNode();
  bool _initialized = false;
  String? _foreignCurrency;
  bool _confirmOriginalChange = false;

  String get _walletKey => _normalizeCurrency(widget.walletCurrency);

  bool _isAllowedForeignCurrency(String currency) {
    final lower = currency.trim().toLowerCase();
    if (lower.isEmpty || lower == 'trl') return false;
    final normalized = _normalizeCurrency(lower);
    return normalized.isNotEmpty && normalized != _walletKey;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.expense;
    _foreignCurrency = initial?.foreignCurrency;
    if (currenciesJSON.isEmpty) {
      _ensureCurrenciesLoaded().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final separator = _decimalSeparator(context);
    final initial = widget.expense;
    if (initial != null) {
      _foreignCurrency = initial.foreignCurrency;
      _originalController.text =
          _editableAmountText(initial.foreignAmount, separator);
      if (initial.confirmed) {
        _bankController.text =
            _editableAmountText(initial.walletAmount, separator);
      }
    }
  }

  @override
  void dispose() {
    _originalController.dispose();
    _bankController.dispose();
    _originalFocus.dispose();
    _bankFocus.dispose();
    super.dispose();
  }

  double? get _originalAmount => _parsePositiveAmount(_originalController.text);

  int get _maxBankDecimals => widget.decimals.clamp(0, 20);

  ForeignExpense? _calculatePreview({
    double? originalAmount,
    double? bankAmount,
  }) {
    final foreign = _foreignCurrency;
    final original = originalAmount ?? _originalAmount;
    if (foreign == null ||
        !_isAllowedForeignCurrency(foreign) ||
        original == null) {
      return null;
    }
    return ForeignExpense.calculate(
      foreignCurrency: foreign,
      walletCurrency: widget.walletCurrency,
      foreignAmount: original,
      decimals: widget.decimals,
      settings: appStateSettings,
      bankAmount: bankAmount,
      previous: widget.expense,
    );
  }

  bool _marketRateAvailable(double? original) {
    final probe = _calculatePreview(originalAmount: original, bankAmount: 1);
    if (probe != null) return probe.rate != null;
    return false;
  }

  Future<void> _pickCurrency() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => _CurrencyPickerSheet(
        walletCurrency: widget.walletCurrency,
        selectedCurrency: _foreignCurrency,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _foreignCurrency = picked;
        _confirmOriginalChange = false;
      });
    }
  }

  void _setBankAmount(double amount) {
    final separator = _decimalSeparator(context);
    setState(() {
      _bankController.text = _editableAmountText(amount, separator);
    });
  }

  void _accept() {
    final original = _originalAmount;
    final bankText = _bankController.text.trim();
    final bankParsed =
        bankText.isEmpty ? null : _parsePositiveAmountDetailed(bankText);
    if (bankText.isNotEmpty &&
        (bankParsed == null || bankParsed.fractionDigits > _maxBankDecimals)) {
      return;
    }
    final bank = bankParsed?.value;
    final preview = _calculatePreview(
      originalAmount: original,
      bankAmount: bank,
    );
    if (preview == null) return;
    final initial = widget.expense;
    final originalChanged = initial != null &&
        _foreignCurrency == initial.foreignCurrency &&
        _walletKey == initial.walletCurrency &&
        original != null &&
        (original - initial.foreignAmount).abs() > 1e-9;
    if (originalChanged && !_confirmOriginalChange) return;
    Navigator.of(context).pop(_FxEditorResult(preview));
  }

  void _remove() {
    Navigator.of(context).pop(const _FxEditorResult(null));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final initial = widget.expense;
    final originalText = _originalController.text.trim();
    final originalParsed = _parsePositiveAmountDetailed(originalText);
    final original = originalParsed?.value;
    final originalInvalid = originalText.isNotEmpty && original == null;
    final bankText = _bankController.text.trim();
    final bankParsed =
        bankText.isEmpty ? null : _parsePositiveAmountDetailed(bankText);
    final bank = bankParsed?.value;
    final bankPrecisionInvalid =
        bankParsed != null && bankParsed.fractionDigits > _maxBankDecimals;
    final bankInvalid =
        bankText.isNotEmpty && (bank == null || bankPrecisionInvalid);
    final foreignAllowed = _foreignCurrency != null &&
        _isAllowedForeignCurrency(_foreignCurrency!);

    final preview =
        foreignAllowed && !originalInvalid && !bankInvalid && original != null
            ? _calculatePreview(originalAmount: original, bankAmount: bank)
            : null;

    final rateAvailable = foreignAllowed && original != null
        ? _marketRateAvailable(original)
        : true;
    final originalChanged = initial != null &&
        foreignAllowed &&
        _foreignCurrency == initial.foreignCurrency &&
        _walletKey == initial.walletCurrency &&
        original != null &&
        (original - initial.foreignAmount).abs() > 1e-9;
    final currencyChanged = initial != null &&
        foreignAllowed &&
        _foreignCurrency != initial.foreignCurrency;

    final marketRateUnavailable =
        foreignAllowed && original != null && !rateAvailable;
    final needsBankAmount = marketRateUnavailable && bankText.isEmpty;
    final bankLooksConfirmed =
        bankText.isNotEmpty && bank != null && !bankPrecisionInvalid;
    final bankLabel = marketRateUnavailable
        ? 'fx-bank-amount-required'.tr()
        : 'fx-bank-amount'.tr();
    final String? bankHelper = bankLooksConfirmed
        ? 'fx-bank-amount-confirmed-helper'.tr()
        : marketRateUnavailable
            ? null
            : 'fx-bank-amount-helper'.tr();
    final canApply = preview != null &&
        !originalInvalid &&
        !bankInvalid &&
        (!originalChanged || _confirmOriginalChange);

    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height - insets;
    final maxHeight = (availableHeight * 0.92).clamp(240.0, double.infinity);

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'fx-title'.tr(),
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    key: _editorCloseKey,
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'cancel'.tr(),
                    icon: const Icon(Icons.close),
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Flexible(
              child: SingleChildScrollView(
                key: _editorKey,
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CurrencySelector(
                      currency: _foreignCurrency,
                      onTap: _pickCurrency,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: _originalFieldKey,
                      controller: _originalController,
                      focusNode: _originalFocus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        LengthLimitingTextInputFormatter(20),
                      ],
                      autocorrect: false,
                      enableSuggestions: false,
                      style: textTheme.bodyLarge
                          ?.copyWith(color: scheme.onSurface),
                      onChanged: (_) => setState(() {
                        _confirmOriginalChange = false;
                      }),
                      onSubmitted: (_) => _bankFocus.requestFocus(),
                      decoration: InputDecoration(
                        labelText: 'fx-original-amount'.tr(),
                        hintText: '0${_decimalSeparator(context)}00',
                        suffixText: _foreignCurrency?.toUpperCase(),
                        errorText:
                            originalInvalid ? 'fx-original-invalid'.tr() : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    if (needsBankAmount) ...[
                      const SizedBox(height: 10),
                      _InfoBox(
                        icon: Icons.info_outline,
                        child: Text(
                          '${'fx-no-rate'.tr()}\n${'fx-no-rate-requires-bank'.tr()}',
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      key: _bankFieldKey,
                      controller: _bankController,
                      focusNode: _bankFocus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.done,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        LengthLimitingTextInputFormatter(20),
                      ],
                      autocorrect: false,
                      enableSuggestions: false,
                      style: textTheme.bodyLarge
                          ?.copyWith(color: scheme.onSurface),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: bankLabel,
                        hintText: '0${_decimalSeparator(context)}00',
                        suffixText: widget.walletCurrency.toUpperCase(),
                        helperText: bankHelper,
                        helperMaxLines: 2,
                        errorText: bankInvalid
                            ? (bankPrecisionInvalid
                                ? 'fx-bank-precision'.tr()
                                : 'fx-bank-invalid'.tr())
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    if (bankText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () {
                            _bankController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.clear, size: 16),
                          label: Text('fx-clear'.tr()),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ],
                    if (preview != null &&
                        preview.quoteAmount != null &&
                        bankText.isEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ActionChip(
                          key: _useEstimateKey,
                          avatar: const Icon(Icons.check, size: 16),
                          label: Text(
                            '${'fx-use-estimate'.tr()} '
                            '(${_formatMoneyWithCode(context, preview.quoteAmount!, widget.walletCurrency, widget.decimals)})',
                          ),
                          onPressed: () => _setBankAmount(preview.quoteAmount!),
                        ),
                      ),
                    ],
                    if (widget.initialAmount != null &&
                        widget.initialAmount! > 0 &&
                        (bank == null ||
                            (bank - widget.initialAmount!).abs() > 1e-9)) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ActionChip(
                          key: _useInitialAmountKey,
                          avatar: const Icon(Icons.receipt_long, size: 16),
                          label: Text(
                            '${'fx-use-initial-amount'.tr()} '
                            '(${_formatMoneyWithCode(context, widget.initialAmount!, widget.walletCurrency, widget.decimals)})',
                          ),
                          onPressed: () =>
                              _setBankAmount(widget.initialAmount!),
                        ),
                      ),
                    ],
                    if (currencyChanged) ...[
                      const SizedBox(height: 10),
                      _InfoBox(
                        icon: Icons.info_outline,
                        child: Text('fx-currency-changed-notice'.tr()),
                      ),
                    ],
                    if (originalChanged) ...[
                      const SizedBox(height: 10),
                      _InfoBox(
                        key: const Key('fx-change-original-check'),
                        icon: Icons.edit_outlined,
                        useTertiary: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'fx-change-original'.tr(),
                              style: textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text('fx-change-original-notice'.tr()),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Checkbox(
                                  key: _changeOriginalCheckboxKey,
                                  value: _confirmOriginalChange,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (value) => setState(() {
                                    _confirmOriginalChange = value ?? false;
                                  }),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() {
                                      _confirmOriginalChange =
                                          !_confirmOriginalChange;
                                    }),
                                    child: Text(
                                      'fx-change-original-confirm'.tr(),
                                      style: textTheme.bodyMedium,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (preview != null) ...[
                      const SizedBox(height: 14),
                      _EditorPreview(
                        key: _previewKey,
                        expense: preview,
                        walletCurrency: widget.walletCurrency,
                        decimals: widget.decimals,
                        noMarketRate: !rateAvailable,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (initial != null) ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: _removeKey,
                        onPressed: _remove,
                        icon: const Icon(Icons.delete_outline),
                        label: Text('fx-remove'.tr()),
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text('cancel'.tr()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          key: _applyKey,
                          onPressed: canApply ? _accept : null,
                          icon: const Icon(Icons.check, size: 18),
                          label: Text('apply'.tr()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurrencySelector extends StatelessWidget {
  const _CurrencySelector({required this.currency, required this.onTap});

  final String? currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final name = currency == null ? '' : _currencyName(currency!);
    final label = currency == null
        ? 'fx-choose-currency'.tr()
        : (name.isEmpty
            ? currency!.toUpperCase()
            : '${currency!.toUpperCase()} · $name');
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: _currencySelectorKey,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.public, size: 20, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'fx-currency-label'.tr(),
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      key: _currencySelectedTextKey,
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: currency == null
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorPreview extends StatelessWidget {
  const _EditorPreview({
    super.key,
    required this.expense,
    required this.walletCurrency,
    required this.decimals,
    required this.noMarketRate,
  });

  final ForeignExpense expense;
  final String walletCurrency;
  final int decimals;
  final bool noMarketRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final wallet = walletCurrency;
    final quote = expense.quoteAmount;
    final rateDate = _expenseRateDate(expense);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withOpacity(
          theme.brightness == Brightness.dark ? 0.35 : 0.55,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusBadge(confirmed: expense.confirmed),
              _LabelValue(
                label: expense.confirmed
                    ? 'fx-confirmed-wallet'.tr()
                    : 'fx-estimated-wallet'.tr(),
                value: _formatMoneyWithCode(
                  context,
                  expense.walletAmount,
                  wallet,
                  decimals,
                ),
              ),
            ],
          ),
          if (!expense.confirmed) ...[
            const SizedBox(height: 4),
            Text(
              'fx-estimate-note'.tr(),
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (expense.confirmed && quote != null) ...[
            const SizedBox(height: 4),
            _LabelValue(
              label: 'fx-estimated-wallet'.tr(),
              value: _formatMoneyWithCode(context, quote, wallet, decimals),
            ),
            const SizedBox(height: 6),
            _MarketDifferenceView(
              expense: expense,
              walletCurrency: wallet,
              decimals: decimals,
              showCaption: true,
            ),
          ],
          if (expense.confirmed && quote == null) ...[
            const SizedBox(height: 4),
            Text(
              'fx-no-estimate'.tr(),
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (expense.rate != null) ...[
            const SizedBox(height: 6),
            _LabelValue(
              label: 'fx-market-rate'.tr(),
              value: _rateLine(
                context,
                expense.foreignCurrency,
                expense.rate!,
                wallet,
              ),
            ),
          ] else if (noMarketRate) ...[
            const SizedBox(height: 6),
            Text(
              'fx-no-rate-using-bank'.tr(),
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 4),
          if (rateDate != null)
            _LabelValue(
              label: 'fx-reference-date'.tr(),
              value: _formatStoredDate(context, rateDate),
            )
          else
            _LabelValue(
              label: 'fx-captured'.tr(),
              value: _formatDate(context, expense.capturedAt),
            ),
        ],
      ),
    );
  }
}

class _CurrencyPickerSheet extends StatefulWidget {
  const _CurrencyPickerSheet({
    required this.walletCurrency,
    required this.selectedCurrency,
  });

  final String walletCurrency;
  final String? selectedCurrency;

  @override
  State<_CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<_CurrencyPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  String get _walletKey => _normalizeCurrency(widget.walletCurrency);

  @override
  void initState() {
    super.initState();
    if (currenciesJSON.isEmpty) {
      _ensureCurrenciesLoaded().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isExcluded(String key) {
    final lower = key.trim().toLowerCase();
    if (lower == 'trl') return true;
    final normalized = _normalizeCurrency(lower);
    return normalized.isEmpty ||
        normalized == 'trl' ||
        normalized == _walletKey ||
        lower == _walletKey;
  }

  bool _isNotKnownToken(String key) {
    final info = currenciesJSON[key];
    return info is Map && info['NotKnown'] == true;
  }

  bool _isRecognizedFiat(String key) {
    final info = currenciesJSON[key];
    if (info is! Map || info['NotKnown'] == true) return false;
    final country = info['CountryName']?.toString().trim();
    return country != null && country.isNotEmpty;
  }

  String _currencyCode(String key) {
    final info = currenciesJSON[key];
    final code = info is Map ? info['Code']?.toString().trim() : null;
    return code != null && code.isNotEmpty ? code : key;
  }

  List<String> _filteredKeys() {
    final query = _query.trim().toLowerCase();
    final keys = currenciesJSON.keys.where((key) {
      if (_isExcluded(key)) return false;
      if (query.isEmpty) return true;
      final info = currenciesJSON[key];
      final fields = <String>[
        key,
        if (info is Map) ...[
          info['Code']?.toString() ?? '',
          info['Currency']?.toString() ?? '',
          info['CountryName']?.toString() ?? '',
          info['Symbol']?.toString() ?? '',
        ],
      ];
      return fields.any((field) => field.toLowerCase().contains(query));
    }).toList();
    keys.sort((a, b) {
      final aCode = _currencyCode(a);
      final bCode = _currencyCode(b);
      final aExact = query.isNotEmpty &&
          (a.toLowerCase() == query || aCode.toLowerCase() == query);
      final bExact = query.isNotEmpty &&
          (b.toLowerCase() == query || bCode.toLowerCase() == query);
      if (aExact != bExact) return aExact ? -1 : 1;
      final aToken = _isNotKnownToken(a);
      final bToken = _isNotKnownToken(b);
      if (aToken != bToken) return aToken ? 1 : -1;
      final aFiat = _isRecognizedFiat(a);
      final bFiat = _isRecognizedFiat(b);
      if (aFiat != bFiat) return aFiat ? -1 : 1;
      final byCode = aCode.toLowerCase().compareTo(bCode.toLowerCase());
      if (byCode != 0) return byCode;
      return a.compareTo(b);
    });
    return keys;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final keys = _filteredKeys();
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height - insets;
    final maxHeight = (availableHeight * 0.88).clamp(240.0, double.infinity);

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          key: _currencyPickerKey,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'fx-choose-currency'.tr(),
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'cancel'.tr(),
                    icon: const Icon(Icons.close),
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 10),
              child: TextField(
                key: _currencySearchKey,
                controller: _searchController,
                autocorrect: false,
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'search-currencies-placeholder'.tr(),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.clear),
                          tooltip: 'fx-clear'.tr(),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  isDense: true,
                ),
              ),
            ),
            Flexible(
              child: keys.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'no-currencies-found'.tr(),
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: keys.length,
                      itemBuilder: (context, index) {
                        final key = keys[index];
                        final info = currenciesJSON[key];
                        final code = _currencyCode(key);
                        final name = (info is Map
                                ? info['Currency']?.toString().trim()
                                : null) ??
                            '';
                        final country = (info is Map
                                ? info['CountryName']?.toString().trim()
                                : null) ??
                            '';
                        final symbol = (info is Map
                                ? info['Symbol']?.toString().trim()
                                : null) ??
                            '';
                        final leadingText =
                            symbol.isNotEmpty ? symbol : code.toUpperCase();
                        final title = [
                          code.toUpperCase(),
                          if (name.isNotEmpty) name,
                        ].join(' · ');
                        final selected = widget.selectedCurrency == key;
                        return ListTile(
                          key: Key('fx-currency-option-$key'),
                          dense: true,
                          leading: Container(
                            width: 40,
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              leadingText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: textTheme.labelMedium?.copyWith(
                                color: scheme.onSecondaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          title: Text(
                            title,
                            style: textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: country.isEmpty
                              ? null
                              : Text(
                                  country,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          trailing: selected
                              ? Icon(
                                  Icons.check_circle,
                                  color: scheme.primary,
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(key),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
