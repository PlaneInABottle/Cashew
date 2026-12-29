// Older wallets defaulted to TRL in Turkey even though amounts were entered
// in today's lira. Only the rate key changes, never the stored amounts.
String? currentCurrencyCode(String? currency) =>
    currency == 'trl' ? 'try' : currency;

/// Candidate keys for resolving a stored currency rate. Exact custom-currency
/// key identity is checked first; lowercase/legacy forms are fallbacks only.
List<String> currencyRateLookupCandidates(String? currency) {
  if (currency == null || currency.trim().isEmpty) return const [];
  final trimmed = currency.trim();
  final lower = trimmed.toLowerCase();
  final legacyCanonical = currentCurrencyCode(lower);
  if (legacyCanonical != null && legacyCanonical != lower) {
    // Legacy TRL must always resolve through modern TRY, never the pre-2005
    // devaluation rate even if both keys are stored in the same map.
    return [legacyCanonical];
  }
  final keys = <String>[];
  void add(String? key) {
    if (key == null || key.isEmpty || keys.contains(key)) return;
    keys.add(key);
  }

  add(currency);
  add(trimmed);
  add(currentCurrencyCode(trimmed));
  add(lower);
  add(currentCurrencyCode(lower));
  return keys;
}

/// Finds the actual stored map key for [currency], preserving custom key
/// spelling while still supporting case-insensitive fallbacks for legacy data.
String? findCurrencyRateMapKey(Object? source, String? currency) {
  if (source is! Map) return null;
  final candidates = currencyRateLookupCandidates(currency);
  if (candidates.isEmpty) return null;
  for (final candidate in candidates) {
    if (source.containsKey(candidate)) return candidate;
  }
  final lowered = {
    for (final candidate in candidates) candidate.toLowerCase(),
  };
  final keys = source.keys.map((key) => key.toString()).toList()..sort();
  for (final key in keys) {
    if (lowered.contains(key.toLowerCase())) return key;
  }
  return null;
}

Object? rawCurrencyRateValue(Object? source, String? currency) {
  final key = findCurrencyRateMapKey(source, currency);
  if (key == null) return null;
  return (source as Map)[key];
}

double exchangeRateFor(String? currency, Map<String, dynamic> settings) {
  final key = currentCurrencyCode(currency);
  if (key == null || key.isEmpty) return 1;
  final Object? value = rawCurrencyRateValue(
        settings['customCurrencyAmounts'],
        currency,
      ) ??
      rawCurrencyRateValue(settings['cachedCurrencyExchange'], currency);
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 1;
}
