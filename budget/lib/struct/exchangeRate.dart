// Older wallets defaulted to TRL in Turkey even though amounts were entered
// in today's lira. Only the rate key changes, never the stored amounts.
String? currentCurrencyCode(String? currency) =>
    currency == 'trl' ? 'try' : currency;

double exchangeRateFor(String? currency, Map<String, dynamic> settings) {
  final key = currentCurrencyCode(currency);
  if (key == null || key.isEmpty) return 1;
  final num? rate = settings['customCurrencyAmounts']?[key] ??
      settings['cachedCurrencyExchange']?[key];
  return rate?.toDouble() ?? 1;
}
