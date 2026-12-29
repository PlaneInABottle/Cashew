import 'dart:math' as math;

import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/exchangeRate.dart';
import 'package:intl/intl.dart' as intl;

/// Currency search and display helpers shared by wallet, FX and rate screens.
/// Display-only: persisted rates and FX calculations stay untouched.

bool isTurkishLocaleCode(String localeCode) {
  final normalized = localeCode.trim().toLowerCase().replaceAll('_', '-');
  return normalized == 'tr' || normalized.startsWith('tr-');
}

String normalizeCurrencySearchText(String input) {
  var value = input.trim().toLowerCase();
  const replacements = <String, String>{
    'ı': 'i',
    'ü': 'u',
    'ö': 'o',
    'ş': 's',
    'ğ': 'g',
    'ç': 'c',
    'â': 'a',
    'î': 'i',
    'û': 'u',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    '\u0307': '',
    '’': '',
    "'": '',
  };
  replacements.forEach((from, to) {
    value = value.replaceAll(from, to);
  });
  return value.replaceAll(RegExp(r'\s+'), ' ').trim();
}

const Map<String, List<String>> _turkishCurrencyAliases = {
  'usd': [
    'dolar',
    'abd dolari',
    'abd dolar',
    'amerikan dolari',
    'us dolar',
    'us dollar',
  ],
  'eur': ['avro', 'euro'],
  'gbp': ['sterlin', 'ingiliz sterlini', 'ingiliz sterlin', 'pound'],
  'try': [
    'turk lirasi',
    'turk lira',
    'turkiye lirasi',
    'lira',
    'turkish lira',
  ],
  'jpy': ['yen', 'japon yeni'],
  'chf': ['frank', 'isvicre frangi'],
  'cad': ['kanada dolari'],
  'aud': ['avustralya dolari'],
  'nzd': ['yeni zelanda dolari'],
  'cny': ['yuan', 'cin yuani'],
  'rub': ['ruble', 'rus rublesi'],
  'inr': ['rupi', 'hindistan rupisi'],
  'aed': ['dirhem', 'bae dirhemi'],
  'sar': ['riyal', 'suudi arabistan riyali'],
  'sek': ['isvec kronu'],
  'nok': ['norvec kronu'],
};

const Map<String, String> _turkishCurrencyNames = {
  'usd': 'ABD Doları',
  'eur': 'Euro',
  'gbp': 'İngiliz Sterlini',
  'try': 'Türk Lirası',
  'jpy': 'Japon Yeni',
  'chf': 'İsviçre Frangı',
  'cad': 'Kanada Doları',
  'aud': 'Avustralya Doları',
  'nzd': 'Yeni Zelanda Doları',
  'cny': 'Çin Yuanı',
  'rub': 'Rus Rublesi',
  'inr': 'Hindistan Rupisi',
  'aed': 'BAE Dirhemi',
  'sar': 'Suudi Arabistan Riyali',
  'sek': 'İsveç Kronu',
  'nok': 'Norveç Kronu',
  'btc': 'Bitcoin',
};

String _normalizedCurrencyKey(String currency) {
  final lower = currency.trim().toLowerCase();
  return currentCurrencyCode(lower) ?? lower;
}

List<String> currencySearchFields(String key) {
  final rawKey = key.trim();
  final lowerKey = rawKey.toLowerCase();
  final normalizedKey = _normalizedCurrencyKey(rawKey);
  final dynamic info = currenciesJSON[key] ??
      currenciesJSON[lowerKey] ??
      currenciesJSON[normalizedKey];
  final fields = <String>{rawKey, lowerKey, normalizedKey};
  if (info is Map) {
    for (final field in const ['Code', 'Currency', 'CountryName', 'Symbol']) {
      final value = info[field]?.toString().trim();
      if (value != null && value.isNotEmpty) fields.add(value);
    }
  }
  for (final candidate in [lowerKey, normalizedKey]) {
    final aliases = _turkishCurrencyAliases[candidate];
    if (aliases != null) fields.addAll(aliases);
  }
  return fields
      .map(normalizeCurrencySearchText)
      .where((value) => value.isNotEmpty)
      .toList();
}

bool currencyMatchesSearch(String key, String query) {
  final normalizedQuery = normalizeCurrencySearchText(query);
  if (normalizedQuery.isEmpty) return true;
  return currencySearchFields(key)
      .any((field) => field.contains(normalizedQuery));
}

String localizedCurrencyName(String? currency, {required String localeCode}) {
  if (currency == null) return '';
  final lower = currency.trim().toLowerCase();
  final normalized = _normalizedCurrencyKey(lower);
  if (isTurkishLocaleCode(localeCode)) {
    final localized =
        _turkishCurrencyNames[normalized] ?? _turkishCurrencyNames[lower];
    if (localized != null) return localized;
  }
  final dynamic info = currenciesJSON[currency] ??
      currenciesJSON[lower] ??
      currenciesJSON[normalized];
  if (info is Map) {
    final name = info['Currency']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    final country = info['CountryName']?.toString().trim();
    if (country != null && country.isNotEmpty) return country;
  }
  return '';
}

String currencyListSubtitle(String? currency, {required String localeCode}) {
  if (currency == null) return '';
  final lower = currency.trim().toLowerCase();
  final normalized = _normalizedCurrencyKey(lower);
  if (isTurkishLocaleCode(localeCode)) {
    final localized =
        _turkishCurrencyNames[normalized] ?? _turkishCurrencyNames[lower];
    if (localized != null) return localized;
  }
  final dynamic info = currenciesJSON[currency] ??
      currenciesJSON[lower] ??
      currenciesJSON[normalized];
  if (info is Map) {
    final country = info['CountryName']?.toString().trim();
    if (country != null && country.isNotEmpty) return country;
    return info['Currency']?.toString().trim() ?? '';
  }
  return '';
}

double? _positiveRate(dynamic value) {
  if (value is num && value.isFinite && value > 0) return value.toDouble();
  return null;
}

/// Returns the genuine rate stored for display (custom override first, then
/// cached market rate), or null when no usable rate exists. Never invents 1:1.
double? _positiveStoredRate(Object? source, String currencyKey) {
  if (source is! Map) return null;
  for (final candidate in currencyRateLookupCandidates(currencyKey)) {
    if (source.containsKey(candidate)) {
      final rate = _positiveRate(source[candidate]);
      if (rate != null) return rate;
    }
  }
  final candidates = {
    for (final candidate in currencyRateLookupCandidates(currencyKey))
      candidate.toLowerCase(),
  };
  if (candidates.isEmpty) return null;
  final keys = source.keys.map((key) => key.toString()).toList()..sort();
  for (final key in keys) {
    if (candidates.contains(key.toLowerCase())) {
      final rate = _positiveRate(source[key]);
      if (rate != null) return rate;
    }
  }
  return null;
}

double? displayedExchangeRateFor(
  String currencyKey,
  Map<String, dynamic> settings,
) {
  final raw = currencyKey.trim();
  if (raw.isEmpty) return null;
  final customRate = _positiveStoredRate(
    settings['customCurrencyAmounts'],
    currencyKey,
  );
  if (customRate != null) return customRate;
  final cachedRate = _positiveStoredRate(
    settings['cachedCurrencyExchange'],
    currencyKey,
  );
  if (cachedRate != null) return cachedRate;
  final normalized = currentCurrencyCode(raw.toLowerCase()) ?? raw.toLowerCase();
  if (normalized == 'usd') return 1;
  return null;
}

/// Formats a displayed exchange rate with locale separators and adaptive
/// precision so ordinary rates stay readable and tiny rates never become zero.
String formatExchangeRateValue(
  double rate, {
  required String localeCode,
  int minimumFractionDigits = 0,
}) {
  if (!rate.isFinite) return '—';
  final magnitude = rate.abs();
  var maxFraction = math.max(minimumFractionDigits, 0);
  if (magnitude >= 1000) {
    maxFraction = math.max(maxFraction, 2);
  } else if (magnitude >= 1) {
    maxFraction = math.max(maxFraction, 4);
  } else if (magnitude >= 0.01) {
    maxFraction = math.max(maxFraction, 6);
  } else if (magnitude > 0) {
    maxFraction = math.max(maxFraction, 6);
    var scaled = magnitude;
    var digits = maxFraction;
    while (scaled < 10 && digits < 20) {
      scaled *= 10;
      digits++;
    }
    maxFraction = digits;
  }
  if (magnitude > 0 && double.parse(rate.toStringAsFixed(maxFraction)) == 0) {
    while (maxFraction < 20 &&
        double.parse(rate.toStringAsFixed(maxFraction)) == 0) {
      maxFraction++;
    }
  }
  if (magnitude > 0 && double.parse(rate.toStringAsFixed(maxFraction)) == 0) {
    final decimalSeparator =
        intl.NumberFormat.decimalPattern(localeCode).symbols.DECIMAL_SEP;
    return rate.toStringAsExponential(4).replaceFirst('.', decimalSeparator);
  }
  final formatter = intl.NumberFormat.decimalPattern(localeCode)
    ..minimumFractionDigits = math.min(minimumFractionDigits, maxFraction)
    ..maximumFractionDigits = maxFraction;
  return formatter.format(rate);
}
