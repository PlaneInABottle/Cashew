import 'exchangeRate.dart';

/// Positive magnitudes only. The normal transaction remains the sole debit.
class ForeignExpense {
  const ForeignExpense({
    required this.foreignCurrency,
    required this.walletCurrency,
    required this.foreignAmount,
    required this.walletAmount,
    required this.quoteAmount,
    required this.rate,
    required this.capturedAt,
    required this.rateDate,
    required this.confirmedAt,
  });

  final String foreignCurrency, walletCurrency;
  final double foreignAmount, walletAmount;
  final double? quoteAmount, rate;
  final DateTime capturedAt;
  final String? rateDate;
  final DateTime? confirmedAt;

  bool get confirmed => confirmedAt != null;
  double? get bankRate => confirmed ? walletAmount / foreignAmount : null;
  double? get difference => confirmed && (quoteAmount ?? 0) > 0
      ? double.parse((walletAmount - quoteAmount!).toStringAsPrecision(12))
      : null;
  double? get differencePercent =>
      difference == null ? null : 100 * difference! / quoteAmount!;

  static bool _valid(double value) =>
      value.isFinite && value > 0 && value <= 999999999999;

  static double? _marketRate(
      Map<String, dynamic> settings, String from, String to) {
    // The provider quotes units per USD. Custom overrides aren't market data.
    final rates = settings['cachedCurrencyExchange'];
    if (rates is! Map) return null;
    double? leg(String key) {
      if (key == 'usd') return 1;
      final value = rates[key];
      return value is num && value.isFinite && value > 0
          ? value.toDouble()
          : null;
    }

    final source = leg(from);
    final target = leg(to);
    if (source == null || target == null) return null;
    final ratio = target / source;
    return ratio.isFinite && ratio > 0 ? ratio : null;
  }

  static ForeignExpense? calculate({
    required String foreignCurrency,
    required String walletCurrency,
    required double foreignAmount,
    required int decimals,
    required Map<String, dynamic> settings,
    double? bankAmount,
    ForeignExpense? previous,
    DateTime? now,
  }) {
    final from = currentCurrencyCode(foreignCurrency.trim().toLowerCase())!;
    final to = currentCurrencyCode(walletCurrency.trim().toLowerCase())!;
    if (from.isEmpty ||
        to.isEmpty ||
        from == to ||
        !_valid(foreignAmount) ||
        decimals < 0 ||
        decimals > 20 ||
        (bankAmount != null && !_valid(bankAmount))) return null;

    final saved = previous != null &&
            previous.foreignCurrency == from &&
            previous.walletCurrency == to
        ? previous
        : null;
    final timestamp = now ?? DateTime.now();
    final rate = saved == null ? _marketRate(settings, from, to) : saved.rate;
    final date =
        saved == null ? settings['cachedCurrencyExchangeDate'] : saved.rateDate;
    double round(double amount) =>
        double.parse(amount.toStringAsFixed(decimals));
    final quote = saved != null && saved.foreignAmount == foreignAmount
        ? saved.quoteAmount
        : rate == null
            ? null
            : round(rate * foreignAmount);
    final usableQuote = quote != null && _valid(quote) ? quote : null;
    final amount = bankAmount == null ? usableQuote : round(bankAmount);
    if (amount == null || !_valid(amount)) return null;
    return ForeignExpense(
      foreignCurrency: from,
      walletCurrency: to,
      foreignAmount: foreignAmount,
      walletAmount: amount,
      quoteAmount: usableQuote,
      rate: rate,
      capturedAt: saved?.capturedAt ?? timestamp,
      rateDate: rate != null && date is String ? date : null,
      confirmedAt: bankAmount == null
          ? null
          : saved != null && saved.walletAmount == amount && saved.confirmed
              ? saved.confirmedAt
              : timestamp,
    );
  }
}
