import 'dart:convert';
import 'dart:io';

import 'package:budget/struct/exchangeRate.dart';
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
