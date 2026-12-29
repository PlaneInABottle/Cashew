import 'package:budget/database/tables.dart';
import 'package:budget/struct/exchangeRate.dart';

enum TransferBalancePlanError {
  invalidAmount,
  invalidCurrency,
  missingExchangeRate,
}

class TransferBalanceAmounts {
  const TransferBalanceAmounts({
    required this.inputCurrency,
    required this.fromCurrency,
    required this.toCurrency,
    required this.enteredAmount,
    required this.fromAmount,
    required this.toAmount,
  });

  final String inputCurrency;
  final String fromCurrency;
  final String toCurrency;
  final double enteredAmount;
  final double fromAmount;
  final double toAmount;
}

class TransferBalancePlanResult {
  const TransferBalancePlanResult._({this.amounts, this.error});

  const TransferBalancePlanResult.success(TransferBalanceAmounts amounts)
      : this._(amounts: amounts);

  const TransferBalancePlanResult.failure(TransferBalancePlanError error)
      : this._(error: error);

  final TransferBalanceAmounts? amounts;
  final TransferBalancePlanError? error;

  bool get isSuccess => amounts != null;
}

String? normalizeTransferCurrency(String? currency) {
  if (currency == null) return null;
  final normalized = currency.trim().toLowerCase();
  if (normalized.isEmpty) return null;
  return currentCurrencyCode(normalized);
}

double? _positiveFiniteRate(Object? value) {
  if (value is! num) return null;
  final rate = value.toDouble();
  if (!rate.isFinite || rate <= 0) return null;
  return rate;
}

double? _rateForCurrency(String currency, Map<String, dynamic> settings) {
  if (currency == 'usd') return 1;
  final custom = settings['customCurrencyAmounts'];
  if (custom is Map) {
    final customKey = findCurrencyRateMapKey(custom, currency);
    if (customKey != null && custom[customKey] != null) {
      return _positiveFiniteRate(custom[customKey]);
    }
  }
  final cached = settings['cachedCurrencyExchange'];
  if (cached is Map) {
    final cachedKey = findCurrencyRateMapKey(cached, currency);
    if (cachedKey != null) {
      return _positiveFiniteRate(cached[cachedKey]);
    }
  }
  return null;
}

double? transferCurrencyRatio(
  String fromCurrency,
  String toCurrency,
  Map<String, dynamic> settings,
) {
  final from = normalizeTransferCurrency(fromCurrency);
  final to = normalizeTransferCurrency(toCurrency);
  if (from == null || to == null) return null;
  if (from == to) return 1;
  final fromRate = _rateForCurrency(from, settings);
  final toRate = _rateForCurrency(to, settings);
  if (fromRate == null || toRate == null) return null;
  final ratio = toRate / fromRate;
  return ratio.isFinite && ratio > 0 ? ratio : null;
}

TransferBalancePlanResult planTransferBalanceAmounts({
  required double enteredAmount,
  required String? inputCurrency,
  required String? fromCurrency,
  required String? toCurrency,
  required Map<String, dynamic> settings,
}) {
  if (!enteredAmount.isFinite) {
    return const TransferBalancePlanResult.failure(
        TransferBalancePlanError.invalidAmount);
  }
  final input = normalizeTransferCurrency(inputCurrency);
  final from = normalizeTransferCurrency(fromCurrency);
  final to = normalizeTransferCurrency(toCurrency);
  if (input == null || from == null || to == null) {
    return const TransferBalancePlanResult.failure(
        TransferBalancePlanError.invalidCurrency);
  }
  final inputToTo = transferCurrencyRatio(input, to, settings);
  if (inputToTo == null) {
    return const TransferBalancePlanResult.failure(
        TransferBalancePlanError.missingExchangeRate);
  }
  final inputToFrom = transferCurrencyRatio(input, from, settings);
  if (inputToFrom == null) {
    return const TransferBalancePlanResult.failure(
        TransferBalancePlanError.missingExchangeRate);
  }
  final toAmount = enteredAmount * inputToTo;
  final fromAmount = -enteredAmount * inputToFrom;
  if (!toAmount.isFinite || !fromAmount.isFinite) {
    return const TransferBalancePlanResult.failure(
        TransferBalancePlanError.invalidAmount);
  }
  return TransferBalancePlanResult.success(
    TransferBalanceAmounts(
      inputCurrency: input,
      fromCurrency: from,
      toCurrency: to,
      enteredAmount: enteredAmount,
      fromAmount: fromAmount,
      toAmount: toAmount,
    ),
  );
}

class TransferBalanceTransactionPlan {
  const TransferBalanceTransactionPlan({
    required this.leftWallet,
    required this.rightWallet,
    required this.amounts,
    required this.leftTitle,
    required this.rightTitle,
    required this.note,
    required this.dateTime,
    required this.objectiveLoanPk,
  });

  final TransactionWallet leftWallet;
  final TransactionWallet rightWallet;
  final TransferBalanceAmounts amounts;
  final String leftTitle;
  final String rightTitle;
  final String note;
  final DateTime dateTime;
  final String? objectiveLoanPk;

  Transaction buildRightTransaction() {
    return Transaction(
      transactionPk: "-1",
      name: rightTitle,
      amount: amounts.toAmount,
      note: note,
      categoryFk: "0",
      walletFk: rightWallet.walletPk,
      dateCreated: dateTime.add(const Duration(seconds: 1)),
      income: amounts.toAmount > 0,
      paid: true,
      skipPaid: false,
      objectiveLoanFk: null,
      pairedTransactionFk: null,
    );
  }

  Transaction buildLeftTransaction() {
    return Transaction(
      transactionPk: "-1",
      name: leftTitle,
      amount: amounts.fromAmount,
      note: note,
      categoryFk: "0",
      walletFk: leftWallet.walletPk,
      dateCreated: dateTime,
      income: amounts.fromAmount > 0,
      paid: true,
      skipPaid: false,
      objectiveLoanFk: objectiveLoanPk,
      pairedTransactionFk: null,
    );
  }
}
