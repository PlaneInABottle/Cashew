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
  final bool updateGlobalState =
      previousExchange is! Map || previousExchange.isEmpty;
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
String getCurrencyString(AllWallets allWallets, {String? currencyKey}) {
  String? selectedWalletCurrency =
      allWallets.indexedByPk[appStateSettings["selectedWalletPk"]]?.currency;
  return currencyKey != null
      ? (currenciesJSON[currencyKey]?["Symbol"] ?? "")
      : selectedWalletCurrency == null
          ? ""
          : (currenciesJSON[selectedWalletCurrency]?["Symbol"] ?? "");
}

double getCurrencyExchangeRate(
  String? currencyKey, {
  Map<String, dynamic>? appStateSettingsPassed,
}) {
  return exchangeRateFor(
      currencyKey, appStateSettingsPassed ?? appStateSettings);
}

double budgetAmountToPrimaryCurrency(AllWallets allWallets, Budget budget) {
  return budget.amount *
      (amountRatioToPrimaryCurrencyGivenPk(allWallets, budget.walletFk));
}

double objectiveAmountToPrimaryCurrency(
    AllWallets allWallets, Objective objective) {
  return objective.amount *
      (amountRatioToPrimaryCurrencyGivenPk(allWallets, objective.walletFk));
}

double categoryBudgetLimitToPrimaryCurrency(
    AllWallets allWallets, CategoryBudgetLimit limit) {
  return limit.amount *
      (amountRatioToPrimaryCurrencyGivenPk(allWallets, limit.walletFk));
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
