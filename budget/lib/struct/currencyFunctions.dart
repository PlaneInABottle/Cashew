import 'package:budget/struct/settings.dart';
import 'package:budget/struct/exchangeRate.dart';
export 'package:budget/struct/exchangeRate.dart' show currentCurrencyCode;
import 'dart:convert';
import 'package:budget/database/tables.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

Map<String, dynamic> currenciesJSON = {};

loadCurrencyJSON() async {
  currenciesJSON = await json.decode(
      await rootBundle.loadString('assets/static/generated/currencies.json'));
}

const Set<String> _fallbackStandardCurrencies = {
  'usd',
  'eur',
  'try',
  'trl',
  'gbp',
  'jpy',
  'cad',
  'aud',
  'chf',
  'cny',
  'inr',
  'btc',
};

bool _isStandardCurrencyCode(String lower) =>
    currenciesJSON.containsKey(lower) ||
    _fallbackStandardCurrencies.contains(lower);

/// Normalized, deterministic currency rate map. Known standard codes are
/// folded to their canonical lowercase form (including legacy `trl` -> `try`)
/// while custom currency keys keep their exact spelling so lookups such as
/// `ALTIN` never silently fall back to 1:1.
Map<String, double> normalizedCurrencyRateMap(Object? source) {
  final legacy = <String, double>{};
  final modern = <String, double>{};
  final custom = <String, double>{};
  if (source is Map) {
    final entries = source.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    for (final entry in entries) {
      final rawKey = entry.key.toString();
      final value = entry.value;
      final double? rate = value is num
          ? (value.isFinite && value > 0 ? value.toDouble() : null)
          : double.tryParse(value?.toString() ?? '');
      if (rate == null || !rate.isFinite || rate <= 0) continue;
      final lower = rawKey.trim().toLowerCase();
      if (_isStandardCurrencyCode(lower)) {
        final normalized = currentCurrencyCode(lower) ?? lower;
        if (normalized == lower) {
          modern[normalized] = rate;
        } else {
          legacy[normalized] = rate;
        }
      } else {
        custom[rawKey] = rate;
      }
    }
  }
  final keys = {...legacy.keys, ...modern.keys, ...custom.keys}.toList()
    ..sort();
  return {
    for (final key in keys)
      key: modern[key] ?? legacy[key] ?? custom[key]!,
  };
}

bool currencyRateMapsEqual(Object? a, Object? b) {
  final left = normalizedCurrencyRateMap(a);
  final right = normalizedCurrencyRateMap(b);
  if (left.length != right.length) return false;
  for (final entry in left.entries) {
    if (right[entry.key] != entry.value) return false;
  }
  return true;
}

/// Immutable copy of the settings that affect currency conversion.
Map<String, dynamic> snapshotCurrencySettings([Map<String, dynamic>? source]) {
  final settings = source ?? appStateSettings;
  return <String, dynamic>{
    'selectedWalletPk': settings['selectedWalletPk'],
    'customCurrencyAmounts': normalizedCurrencyRateMap(
      settings['customCurrencyAmounts'],
    ),
    'cachedCurrencyExchange': normalizedCurrencyRateMap(
      settings['cachedCurrencyExchange'],
    ),
  };
}

AllWallets snapshotAllWallets(AllWallets allWallets) {
  final wallets = List<TransactionWallet>.unmodifiable(allWallets.list);
  return AllWallets(
    list: wallets,
    indexedByPk: Map<String, TransactionWallet>.unmodifiable({
      for (final entry in allWallets.indexedByPk.entries) entry.key: entry.value,
    }),
  );
}

/// Immutable conversion inputs captured once per query/widget update.
///
/// Stream mappers and widgets both render from this snapshot so a delayed
/// database emission or widget rebuild can never pair an old amount with a new
/// symbol, decimals or denominator.
class CurrencyConversionSnapshot {
  final AllWallets allWallets;
  final Map<String, dynamic> settings;
  final String? selectedWalletPk;
  final String? selectedCurrency;
  final int decimals;
  final String symbol;
  final Map<String, double> rates;
  final String semanticKey;

  CurrencyConversionSnapshot._({
    required this.allWallets,
    required this.settings,
    required this.selectedWalletPk,
    required this.selectedCurrency,
    required this.decimals,
    required this.symbol,
    required this.rates,
    required this.semanticKey,
  });

  factory CurrencyConversionSnapshot.capture(
    AllWallets allWallets, {
    Map<String, dynamic>? settings,
  }) {
    final copiedWallets = snapshotAllWallets(allWallets);
    final copiedSettings = snapshotCurrencySettings(settings);
    final selectedWalletPk = copiedSettings['selectedWalletPk']?.toString();
    final selectedWallet = copiedWallets.indexedByPk[selectedWalletPk];
    final selectedCurrency = currentCurrencyCode(selectedWallet?.currency);
    final decimals = selectedWallet?.decimals ?? 2;
    final walletCurrencies = <String>{
      for (final wallet in copiedWallets.list)
        if (currentCurrencyCode(wallet.currency) != null)
          currentCurrencyCode(wallet.currency)!,
    };
    if (selectedCurrency != null && selectedCurrency.isNotEmpty) {
      walletCurrencies.add(selectedCurrency);
    }
    final sortedCurrencies = walletCurrencies.toList()..sort();
    final rates = <String, double>{
      for (final currency in sortedCurrencies)
        currency: exchangeRateFor(currency, copiedSettings),
    };
    final walletSemantics = [
      for (final wallet in copiedWallets.list)
        [wallet.walletPk, currentCurrencyCode(wallet.currency)],
    ]..sort((a, b) => a[0].toString().compareTo(b[0].toString()));
    final symbol = selectedCurrency == null || selectedCurrency.isEmpty
        ? ''
        : (currenciesJSON[selectedCurrency]?['Symbol']?.toString() ?? '');
    final semanticKey = jsonEncode([
      selectedCurrency,
      decimals,
      symbol,
      walletSemantics,
      [for (final entry in rates.entries) [entry.key, entry.value]],
    ]);
    return CurrencyConversionSnapshot._(
      allWallets: copiedWallets,
      settings: Map<String, dynamic>.unmodifiable(copiedSettings),
      selectedWalletPk: selectedWalletPk,
      selectedCurrency: selectedCurrency,
      decimals: decimals,
      symbol: symbol,
      rates: Map<String, double>.unmodifiable(rates),
      semanticKey: semanticKey,
    );
  }

  double amountRatioForCurrency(String? currency) {
    return amountRatioToPrimaryCurrency(
      allWallets,
      currency,
      appStateSettingsPassed: settings,
    );
  }

  double amountRatioForWalletPk(String? walletPk) {
    if (walletPk == null) return 1;
    return amountRatioToPrimaryCurrencyGivenPk(
      allWallets,
      walletPk,
      appStateSettingsPassed: settings,
    );
  }
}

Future<bool> getExchangeRates({
  http.Client? client,
  Duration timeout = const Duration(seconds: 8),
}) async {
  print("Getting exchange rates for current wallets");
  // List<String?> uniqueCurrencies =
  //     await database.getUniqueCurrenciesFromWallets();
  final Map<String, dynamic> cachedCurrencyExchange;
  final String? cachedCurrencyExchangeDate;
  final http.Client httpClient = client ?? http.Client();
  try {
    Uri url = Uri.parse(
        "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json");
    http.Response response = await httpClient.get(url).timeout(timeout);
    if (response.statusCode != 200) return false;
    final payload = json.decode(response.body);
    if (payload is! Map<String, dynamic>) return false;
    final rates = payload['usd'];
    if (rates is! Map<String, dynamic>) return false;
    cachedCurrencyExchange = rates;
    if (rates.isEmpty ||
        rates.values.any((v) => v is! num || !v.isFinite || v <= 0)) {
      return false;
    }
    // Persist the provider date together with its rates, not the refresh time.
    final date = payload['date'];
    cachedCurrencyExchangeDate =
        date is String && DateTime.tryParse(date) != null ? date : null;
  } catch (e) {
    print("Error getting currency rates: " + e.toString());
    return false;
  } finally {
    if (client == null) httpClient.close();
  }
  // Keep any existing cache untouched until a complete, valid response arrived.
  final previousExchange = appStateSettings["cachedCurrencyExchange"];
  final previousExchangeDate = appStateSettings["cachedCurrencyExchangeDate"];
  final bool hadUsableCache = previousExchange is Map && previousExchange.isNotEmpty;
  final bool ratesChanged =
      !currencyRateMapsEqual(previousExchange, cachedCurrencyExchange);
  final bool updateGlobalState = !hadUsableCache || ratesChanged;
  if (hadUsableCache &&
      !ratesChanged &&
      previousExchangeDate == cachedCurrencyExchangeDate) {
    return true;
  }
  try {
    appStateSettings['cachedCurrencyExchangeDate'] = cachedCurrencyExchangeDate;
    await updateSettings(
      "cachedCurrencyExchange",
      cachedCurrencyExchange,
      updateGlobalState: updateGlobalState,
    );
  } catch (e) {
    appStateSettings["cachedCurrencyExchange"] = previousExchange;
    appStateSettings["cachedCurrencyExchangeDate"] = previousExchangeDate;
    print("Error saving currency rates: " + e.toString());
    return false;
  }
  return true;
}

double amountRatioToPrimaryCurrencyGivenPk(
  AllWallets allWallets,
  String walletPk, {
  Map<String, dynamic>? appStateSettingsPassed,
}) {
  if (allWallets.indexedByPk[walletPk] == null) return 1;
  return amountRatioToPrimaryCurrency(
    allWallets,
    allWallets.indexedByPk[walletPk]?.currency,
    appStateSettingsPassed: appStateSettingsPassed,
  );
}

double amountRatioToPrimaryCurrency(
  AllWallets allWallets,
  String? walletCurrency, {
  Map<String, dynamic>? appStateSettingsPassed,
}) {
  if (walletCurrency == null) {
    return 1;
  }
  if (allWallets
          .indexedByPk[
              (appStateSettingsPassed ?? appStateSettings)["selectedWalletPk"]]
          ?.currency ==
      walletCurrency) {
    return 1;
  }
  if (allWallets.indexedByPk[
          (appStateSettingsPassed ?? appStateSettings)["selectedWalletPk"]] ==
      null) {
    return 1;
  }

  double exchangeRateFromUSDToTarget = getCurrencyExchangeRate(
    allWallets
        .indexedByPk[
            (appStateSettingsPassed ?? appStateSettings)["selectedWalletPk"]]
        ?.currency,
    appStateSettingsPassed: appStateSettingsPassed,
  );
  double exchangeRateFromCurrentToUSD = 1 /
      getCurrencyExchangeRate(
        walletCurrency,
        appStateSettingsPassed: appStateSettingsPassed,
      );
  return exchangeRateFromUSDToTarget * exchangeRateFromCurrentToUSD;
}

double? amountRatioFromToCurrency(
    String walletCurrencyBefore, String walletCurrencyAfter) {
  double exchangeRateFromUSDToTarget =
      getCurrencyExchangeRate(walletCurrencyAfter);
  double exchangeRateFromCurrentToUSD =
      1 / getCurrencyExchangeRate(walletCurrencyBefore);
  return exchangeRateFromUSDToTarget * exchangeRateFromCurrentToUSD;
}

// assume selected wallets currency
String getCurrencyString(AllWallets allWallets,
    {String? currencyKey, Map<String, dynamic>? appStateSettingsPassed}) {
  final settings = appStateSettingsPassed ?? appStateSettings;
  String? selectedWalletCurrency =
      allWallets.indexedByPk[settings["selectedWalletPk"]]?.currency;
  final rawKey = currencyKey ?? selectedWalletCurrency;
  if (rawKey == null) return "";
  final lower = rawKey.trim().toLowerCase();
  final normalized = currentCurrencyCode(lower) ?? lower;
  return (currenciesJSON[normalized]?["Symbol"] ??
          currenciesJSON[lower]?["Symbol"] ??
          currenciesJSON[rawKey]?["Symbol"] ??
          "")
      .toString();
}

double getCurrencyExchangeRate(
  String? currencyKey, {
  Map<String, dynamic>? appStateSettingsPassed,
}) {
  return exchangeRateFor(
      currencyKey, appStateSettingsPassed ?? appStateSettings);
}

double budgetAmountToPrimaryCurrency(AllWallets allWallets, Budget budget,
    {Map<String, dynamic>? appStateSettingsPassed}) {
  return budget.amount *
      (amountRatioToPrimaryCurrencyGivenPk(allWallets, budget.walletFk,
          appStateSettingsPassed: appStateSettingsPassed));
}

double objectiveAmountToPrimaryCurrency(
    AllWallets allWallets, Objective objective,
    {Map<String, dynamic>? appStateSettingsPassed}) {
  return objective.amount *
      (amountRatioToPrimaryCurrencyGivenPk(allWallets, objective.walletFk,
          appStateSettingsPassed: appStateSettingsPassed));
}

double categoryBudgetLimitToPrimaryCurrency(
    AllWallets allWallets, CategoryBudgetLimit limit,
    {Map<String, dynamic>? appStateSettingsPassed}) {
  return limit.amount *
      (amountRatioToPrimaryCurrencyGivenPk(allWallets, limit.walletFk,
          appStateSettingsPassed: appStateSettingsPassed));
}

// Positive (input)
double getAmountRatioWalletTransferTo(AllWallets allWallets, String walletToPk,
    {String? enteredAmountWalletPk}) {
  return amountRatioFromToCurrency(
        allWallets
            .indexedByPk[
                enteredAmountWalletPk ?? appStateSettings["selectedWalletPk"]]!
            .currency!,
        allWallets.indexedByPk[walletToPk]!.currency!,
      ) ??
      1;
}

// Negative (output)
double getAmountRatioWalletTransferFrom(
    AllWallets allWallets, String walletFromPk,
    {String? enteredAmountWalletPk}) {
  return -1 *
      (amountRatioFromToCurrency(
            allWallets
                .indexedByPk[enteredAmountWalletPk ??
                    appStateSettings["selectedWalletPk"]]!
                .currency!,
            allWallets.indexedByPk[walletFromPk]!.currency!,
          ) ??
          1);
}
