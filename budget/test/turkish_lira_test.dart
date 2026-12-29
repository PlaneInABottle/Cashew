import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/exchangeRate.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Turkey defaults to TRY, not the pre-2005 TRL rate', () {
    final currencies = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(currencies.keys.where((k) => currencies[k]['CountryCode'] == 'TR'),
        ['try']);
    expect(currencies['trl']['Symbol'], '₺');
  });

  test('balance labels use the same currency code as the exchange rate', () {
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    );
    appStateSettings['customNumberFormat'] = true;
    final wallets = AllWallets(list: [], indexedByPk: {});
    String balance(String code) => convertToMoney(wallets, 120,
        currencyKey: code,
        addCurrencyName: true,
        forceNonCustomNumberFormat: true);
    expect(balance('trl'), balance('try'));
    expect(balance('trl'), endsWith(' TRY'));
    expect(balance('usd'), endsWith(' USD'));
  });

  test('money formatting follows changes to precision, currency and separators',
      () {
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    );
    appStateSettings.addAll({
      'customNumberFormat': true,
      'numberFormatDecimal': ',',
      'numberFormatDelimiter': '.',
      'numberFormatCurrencyFirst': true,
    });
    final wallets = AllWallets(list: [], indexedByPk: {});
    String render(int digits, String code, {bool compact = false}) =>
        convertToMoney(wallets, 1234.56,
            currencyKey: code,
            decimals: digits,
            forceCompactNumberFormatter: compact);
    expect(render(2, 'try'), '₺1.234,56');
    expect(render(0, 'try'), '₺1.235');
    expect(render(2, 'usd', compact: true), contains('K'));
    // Chart tick rounding must not affect ordinary compact currency labels.
    final compact = render(2, 'usd', compact: true);
    expect(formatChartAmount(wallets, 1256.8), '1,3K');
    expect(formatChartAmount(wallets, 87.11), '87');
    expect(formatChartAmount(wallets, -0.012), '-0,01');
    expect(render(2, 'usd', compact: true), compact);
    appStateSettings['numberFormatDecimal'] = ':';
    expect(render(2, 'try'), '₺1.234:56');
  });

  test('percent labels follow the selected decimal separator', () {
    final previousCustom = appStateSettings['customNumberFormat'];
    final previousDecimal = appStateSettings['numberFormatDecimal'];
    try {
      appStateSettings['customNumberFormat'] = true;
      appStateSettings['numberFormatDecimal'] = ',';
      expect(convertToPercent(524.83, numberDecimals: 2), '524,83%');
      expect(
          convertToPercent(100.0,
              numberDecimals: 2, shouldRemoveTrailingZeroes: true),
          '100%');
      appStateSettings['numberFormatDecimal'] = '.';
      expect(convertToPercent(524.83, numberDecimals: 2), '524.83%');
    } finally {
      appStateSettings['customNumberFormat'] = previousCustom;
      appStateSettings['numberFormatDecimal'] = previousDecimal;
    }
  });

  test('currency totals group modern and legacy lira without rewriting wallets',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final code in ['trl', 'try', 'usd']) {
      await db.into(db.wallets).insert(TransactionWallet(
          walletPk: code,
          name: code,
          currency: code,
          order: 0,
          decimals: 2,
          dateCreated: DateTime(2025)));
      await db.customStatement(
          "INSERT INTO transactions (transaction_pk, name, amount, note, category_fk, wallet_fk, date_created, paid) VALUES (?, 'Test', -10, '', 'cat', ?, 1766880000, 1)",
          [code, code]);
    }
    final totals =
        await db.watchAllWalletsWithDetails(mergeLikeCurrencies: true).first;
    expect(totals, hasLength(2));
    expect(
        totals.singleWhere((w) => w.wallet.currency != 'usd').totalSpent, -20);
    final wallets = await db.getAllWallets();
    expect(
        wallets.map((w) => w.currency), unorderedEquals(['trl', 'try', 'usd']));
    final lira = AllWallets(
        list: wallets.where((w) => w.currency != 'usd').toList(),
        indexedByPk: {});
    expect(lira.allContainSameCurrency(), isTrue);
    expect(lira.containsMultipleAccountsWithSameCurrency(), isTrue);
  });

  test('legacy wallets use modern lira for USD transactions and budgets', () {
    final settings = <String, dynamic>{
      'cachedCurrencyExchange': {
        'usd': 1,
        'trl': 51626794.49138871,
        'try': 51.62679449,
      },
    };
    double rate(String key) => exchangeRateFor(key, settings);
    expect((10 * rate('trl')).toStringAsFixed(2), '516.27');
    expect((1000 * rate('trl')).toStringAsFixed(2), '51626.79');
    expect(rate('trl'), rate('try'));
    settings['customCurrencyAmounts'] = {'try': 50};
    expect(rate('trl'), 50);
    expect(rate('usd'), 1);
  });
}
