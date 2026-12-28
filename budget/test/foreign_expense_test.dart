import 'package:budget/struct/foreignExpense.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final captured = DateTime(2026, 12, 28);
  ForeignExpense? expense(
          {double? bank,
          ForeignExpense? previous,
          double amount = 20,
          String from = 'eur',
          String to = 'usd',
          Map rates = const {'eur': 1 / 1.09},
          int decimals = 2}) =>
      ForeignExpense.calculate(
          foreignCurrency: from,
          walletCurrency: to,
          foreignAmount: amount,
          decimals: decimals,
          bankAmount: bank,
          previous: previous,
          settings: {
            'cachedCurrencyExchange': rates,
            'customCurrencyAmounts': {'eur': 42},
            'cachedCurrencyExchangeDate': '2026-12-25'
          },
          now: previous == null
              ? captured
              : captured.add(const Duration(days: 1)));

  test('a later statement uses the saved market quote, never a custom rate',
      () {
    final estimate = expense()!;
    expect(estimate.walletAmount, 21.80);
    expect(estimate.difference, isNull);
    final paid = expense(previous: estimate, rates: {'eur': 5}, bank: 22.14)!;
    expect(paid.capturedAt, captured);
    expect(paid.rateDate, '2026-12-25');
    expect(paid.bankRate, closeTo(1.107, 1e-9));
    expect(paid.difference, 0.34);
    expect(paid.differencePercent!.toStringAsFixed(2), '1.56');
    expect(expense(previous: paid, bank: 21.8)!.difference, 0);
    expect(expense(previous: paid, bank: 21.7)!.difference, -0.1);
    expect(expense(previous: paid, amount: 40, rates: {})!.walletAmount, 43.60);
  });

  test('missing or invalid rates permit only a real bank debit', () {
    for (final rate in [null, 0, -1, double.nan, double.infinity, 'bad']) {
      expect(expense(rates: {'eur': rate}), isNull);
    }
    final manual = expense(rates: {}, bank: 21)!;
    expect(manual.confirmed, isTrue);
    expect(manual.differencePercent, isNull);
    expect(expense(previous: manual, bank: 22)!.quoteAmount, isNull);
    expect(expense(from: 'USD'), isNull);
    expect(expense(from: 'trl', to: 'try'), isNull);
    expect(expense(bank: 0.001), isNull);
    expect(expense(amount: double.infinity), isNull);
  });

  test('cross rates use both USD legs and wallet precision', () {
    final converted = expense(
        to: 'TRL',
        rates: {'trl': 51626794, 'try': 51.626, 'eur': 0.8},
        decimals: 0)!;
    expect(converted.walletCurrency, 'try');
    expect(converted.walletAmount, 1291);
    expect(expense(previous: converted, to: 'jpy'), isNull);
  });
}
