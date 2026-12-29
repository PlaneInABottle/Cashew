import 'package:budget/database/tables.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/settings.dart';
import 'package:easy_localization/easy_localization.dart' show NumberFormat;
import 'package:universal_io/io.dart' show Platform;

double absoluteZero(double number) {
  if (number == -0) return number.abs();
  return number;
}

bool hasDecimalPoints(double? value) {
  if (value == null) return false;
  String stringValue = value.toString();
  int dotIndex = stringValue.indexOf('.');

  if (dotIndex != -1) {
    for (int i = dotIndex + 1; i < stringValue.length; i++) {
      if (stringValue[i] != '0') {
        return true;
      }
    }
  }

  return false;
}

// Cache only formatter configuration, never amounts or rendered balances.
final _moneyFormats =
    <(String?, String, int?, bool, (int, int)?), NumberFormat>{};

NumberFormat _moneyFormat(
    String? locale, String symbol, int? digits, bool compact,
    {(int, int)? fractions}) {
  final key = (locale, symbol, digits, compact, fractions);
  final existing = _moneyFormats[key];
  if (existing != null) return existing;
  final format = compact
      ? (NumberFormat.compactCurrency(
          locale: locale, decimalDigits: digits, symbol: symbol)
        ..significantDigitsInUse = false)
      : NumberFormat.currency(
          locale: locale, decimalDigits: digits, symbol: symbol);
  if (fractions != null) {
    format.maximumFractionDigits = fractions.$2;
    format.minimumFractionDigits = fractions.$1;
  }
  if (_moneyFormats.length >= 32)
    _moneyFormats.remove(_moneyFormats.keys.first);
  return _moneyFormats[key] = format;
}

String formatChartAmount(AllWallets wallets, double value) {
  final magnitude = value.abs();
  return convertToMoney(
    wallets,
    value,
    forceHideCurrencyName: true,
    getCustomNumberFormat: (digits, locale, symbol) {
      final min = magnitude < 10 ? digits ?? 2 : 0;
      final max = magnitude < 1000 ? min : 1;
      return _moneyFormat(locale, symbol ?? "", digits, true,
          fractions: (min, max));
    },
  );
}

String convertToMoney(AllWallets allWallets, double amount,
    {String? currencyKey,
    double? finalNumber,
    int? decimals,
    bool? allDecimals,
    bool? addCurrencyName,
    bool forceHideCurrencyName = false,
    bool forceAllDecimals = false,
    bool forceNonCustomNumberFormat = false,
    bool forceCustomNumberFormat = false,
    String? customSymbol,
    String Function(String)? editFormattedOutput,
    bool forceCompactNumberFormatter = false,
    bool forceDefaultNumberFormatter = false,
    bool forceAbsoluteZero = true,
    String? localeOverride,
    bool preserveRequestedDecimals = false,
    Map<String, dynamic>? appStateSettingsPassed,
    NumberFormat Function(int? decimalDigits, String? locale, String? symbol)?
        getCustomNumberFormat}) {
  final Map<String, dynamic> settings = appStateSettingsPassed == null
      ? appStateSettings
      : {...appStateSettings, ...appStateSettingsPassed};
  int numberDecimals = decimals ??
      allWallets.indexedByPk[settings["selectedWalletPk"]]?.decimals ??
      2;
  if (!preserveRequestedDecimals && numberDecimals > 2) {
    final parts = (finalNumber ?? amount).toString().split('.');
    if (parts.length > 1 && parts[1].length < numberDecimals) {
      numberDecimals = parts[1].length;
    }
  }

  if (amount == double.infinity || amount == double.negativeInfinity) {
    return "Infinity";
  }
  amount = double.parse(amount.toStringAsFixed(numberDecimals));
  if (forceAbsoluteZero) amount = absoluteZero(amount);
  if (finalNumber != null) {
    finalNumber = double.parse(finalNumber.toStringAsFixed(numberDecimals));
    if (forceAbsoluteZero) finalNumber = absoluteZero(finalNumber);
  }

  int? decimalDigits = forceAllDecimals
      ? decimals
      : allDecimals == true ||
              hasDecimalPoints(finalNumber) ||
              hasDecimalPoints(amount)
          ? numberDecimals
          : 0;
  String? locale = settings["customNumberFormat"] == true
      ? "en-US"
      : (localeOverride ?? Platform.localeName);
  final currencySymbol =
      getCurrencyString(allWallets, currencyKey: currencyKey, appStateSettingsPassed: settings);
  final symbol = customSymbol ?? currencySymbol;

  bool useCustomNumberFormat = forceCustomNumberFormat ||
      (forceNonCustomNumberFormat == false &&
          settings["customNumberFormat"] == true);

  final formatSymbol = useCustomNumberFormat ? "" : symbol;
  final formatter = getCustomNumberFormat != null
      ? getCustomNumberFormat(decimalDigits, locale, formatSymbol)
      : _moneyFormat(
          locale,
          formatSymbol,
          decimalDigits,
          !forceDefaultNumberFormatter &&
              (forceCompactNumberFormatter ||
                  settings["shortNumberFormat"] == "compact"),
        );

  if (!forceHideCurrencyName && currencySymbol.isEmpty) {
    addCurrencyName = true;
  }
  String formatOutput = formatter.format(amount).trim();
  String? currencyName;
  if (addCurrencyName == true) {
    final code = currencyKey ??
        allWallets.indexedByPk[settings["selectedWalletPk"]]?.currency;
    currencyName = " " + (currentCurrencyCode(code) ?? "").toUpperCase();
  }

  if (useCustomNumberFormat) {
    formatOutput = formatOutputWithNewDelimiterAndDecimal(
      appStateSettingsPassed: settings,
      amount: finalNumber ?? amount,
      currencyName: currencyName,
      input: formatOutput,
      delimiter: settings["numberFormatDelimiter"],
      decimal: settings["numberFormatDecimal"],
      symbol: symbol,
    );
  } else if (useCustomNumberFormat == false && currencyName != null) {
    formatOutput = formatOutput + currencyName;
  }

  if (editFormattedOutput != null) {
    return editFormattedOutput(formatOutput);
  }

  return formatOutput;
}

String formatOutputWithNewDelimiterAndDecimal({
  required double amount,
  required String input,
  required String delimiter,
  required String decimal,
  required String symbol,
  required String? currencyName,
  Map<String, dynamic>? appStateSettingsPassed,
}) {
  final Map<String, dynamic> settings = appStateSettingsPassed == null
      ? appStateSettings
      : {...appStateSettings, ...appStateSettingsPassed};
  // Use a placeholder
  input = input.replaceAll(".", "\uFFFD");
  input = input.replaceAll(",", delimiter);
  input = input.replaceAll("\uFFFD", decimal);
  String negativeSign = "";
  if (amount < 0) {
    input = input.replaceRange(0, 1, "");
    negativeSign = "-";
  }
  if (settings["numberFormatCurrencyFirst"] == false) {
    return negativeSign +
        input +
        (symbol.length > 0 ? "  " : "") +
        symbol +
        (currencyName ?? "");
  } else {
    return negativeSign + symbol + input + (currencyName ?? "");
  }
}

int foreignAmountDisplayDecimals(double amount, int minimumDecimals) {
  final minimum = minimumDecimals.clamp(0, 20);
  var raw = amount.toString();
  if (raw.contains('e') || raw.contains('E')) {
    raw = amount.toStringAsFixed(8);
  }
  final dot = raw.indexOf('.');
  if (dot == -1) return minimum;
  var fraction = raw.substring(dot + 1);
  while (fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  final digits = fraction.length.clamp(0, 20);
  return digits > minimum ? digits : minimum;
}

String convertForeignAmountToMoney(
  double amount, {
  required String currencyKey,
  required int decimals,
  String? localeOverride,
}) {
  final normalized = currentCurrencyCode(currencyKey.trim().toLowerCase()) ??
      currencyKey.trim().toLowerCase();
  final code = (currentCurrencyCode(currencyKey.trim().toLowerCase()) ??
          currencyKey.trim())
      .toUpperCase();
  final symbol = currenciesJSON[normalized]?['Symbol']?.toString().trim() ?? '';
  bool appendCode = false;
  if (symbol.isNotEmpty && symbol.toUpperCase() != code) {
    var matches = 0;
    for (final entry in currenciesJSON.entries) {
      if (entry.key.toLowerCase() == 'trl') continue;
      final info = entry.value;
      if (info is Map && (info['Symbol']?.toString().trim() ?? '') == symbol) {
        matches++;
        if (matches > 1) break;
      }
    }
    appendCode = matches > 1;
  }
  return convertToMoney(
    AllWallets(list: const [], indexedByPk: const {}),
    amount,
    currencyKey: normalized,
    decimals: decimals,
    allDecimals: true,
    addCurrencyName: appendCode,
    localeOverride: localeOverride,
    preserveRequestedDecimals: true,
  );
}

String getWalletStringName(AllWallets allWallets, TransactionWallet? wallet) {
  if (wallet == null) return "";
  final code = currentCurrencyCode(wallet.currency)?.toUpperCase();
  if (code == null || code.isEmpty) return wallet.name;
  if (wallet.name == wallet.currency?.toUpperCase() || wallet.name == code) {
    return code;
  }
  final showCode = appStateSettings["showCurrencyLabel"] == true &&
      !allWallets.allContainSameCurrency();
  return showCode ? "${wallet.name} ($code)" : wallet.name;
}
