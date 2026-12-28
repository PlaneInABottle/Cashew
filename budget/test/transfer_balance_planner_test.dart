import 'package:budget/database/tables.dart';
import 'package:budget/struct/exchangeRate.dart';
import 'package:budget/struct/transferBalance.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionWallet _wallet(String pk, String name, String currency) {
  return TransactionWallet(
    walletPk: pk,
    name: name,
    dateCreated: DateTime(2026, 1, 1),
    order: 0,
    currency: currency,
    decimals: 2,
  );
}

void main() {
  group('transfer balance amounts', () {
    test('same normalized currency needs no rate', () {
      final result = planTransferBalanceAmounts(
        enteredAmount: -25,
        inputCurrency: 'TRL',
        fromCurrency: 'try',
        toCurrency: 'TRY',
        settings: const {},
      );
      expect(result.isSuccess, isTrue);
      expect(result.amounts!.inputCurrency, 'try');
      expect(result.amounts!.fromCurrency, 'try');
      expect(result.amounts!.toCurrency, 'try');
      expect(result.amounts!.fromAmount, 25);
      expect(result.amounts!.toAmount, -25);
    });

    test('forward and reverse convert from the input currency via USD base',
        () {
      final settings = <String, dynamic>{
        'cachedCurrencyExchange': {
          'usd': 1,
          'eur': 0.5,
          'try': 40,
        },
      };
      final forward = planTransferBalanceAmounts(
        enteredAmount: 10,
        inputCurrency: 'EUR',
        fromCurrency: 'usd',
        toCurrency: 'trl',
        settings: settings,
      );
      expect(forward.isSuccess, isTrue);
      expect(forward.amounts!.fromAmount, closeTo(-20, 1e-9));
      expect(forward.amounts!.toAmount, closeTo(800, 1e-9));

      final reverse = planTransferBalanceAmounts(
        enteredAmount: -10,
        inputCurrency: 'eur',
        fromCurrency: 'usd',
        toCurrency: 'trl',
        settings: settings,
      );
      expect(reverse.isSuccess, isTrue);
      expect(reverse.amounts!.fromAmount, closeTo(20, 1e-9));
      expect(reverse.amounts!.toAmount, closeTo(-800, 1e-9));
    });

    test('custom rate overrides cache and USD is always base one', () {
      final settings = <String, dynamic>{
        'customCurrencyAmounts': {'try': 50},
        'cachedCurrencyExchange': {'try': 40},
      };
      final result = planTransferBalanceAmounts(
        enteredAmount: 10,
        inputCurrency: 'usd',
        fromCurrency: 'usd',
        toCurrency: 'try',
        settings: settings,
      );
      expect(result.isSuccess, isTrue);
      expect(result.amounts!.fromAmount, -10);
      expect(result.amounts!.toAmount, 500);
    });

    test('missing or invalid cross rates fail closed', () {
      final missing = planTransferBalanceAmounts(
        enteredAmount: 10,
        inputCurrency: 'eur',
        fromCurrency: 'eur',
        toCurrency: 'try',
        settings: const {
          'cachedCurrencyExchange': {'eur': 2},
        },
      );
      expect(missing.isSuccess, isFalse);
      expect(missing.amounts, isNull);
      expect(missing.error, TransferBalancePlanError.missingExchangeRate);

      for (final bad in [null, 0, -1, double.nan, double.infinity, 'bad']) {
        final result = planTransferBalanceAmounts(
          enteredAmount: 10,
          inputCurrency: 'usd',
          fromCurrency: 'usd',
          toCurrency: 'try',
          settings: {
            'cachedCurrencyExchange': {'try': bad},
          },
        );
        expect(result.isSuccess, isFalse, reason: 'rate=$bad');
        expect(result.error, TransferBalancePlanError.missingExchangeRate);
      }

      final badCustom = planTransferBalanceAmounts(
        enteredAmount: 10,
        inputCurrency: 'usd',
        fromCurrency: 'usd',
        toCurrency: 'try',
        settings: const {
          'customCurrencyAmounts': {'try': 0},
          'cachedCurrencyExchange': {'try': 40},
        },
      );
      expect(badCustom.isSuccess, isFalse);
      expect(badCustom.error, TransferBalancePlanError.missingExchangeRate);

      // The shared fallback remains unchanged for other app surfaces.
      expect(exchangeRateFor('missing', const {}), 1);
    });
  });

  group('transfer balance transaction plan', () {
    test('right is destination first and loan is only on the left row', () {
      final left = _wallet('bank', 'Bank', 'usd');
      final right = _wallet('cash', 'Cash', 'usd');
      final amounts = planTransferBalanceAmounts(
        enteredAmount: -100,
        inputCurrency: 'usd',
        fromCurrency: 'usd',
        toCurrency: 'usd',
        settings: const {},
      ).amounts!;
      final date = DateTime(2026, 12, 29, 10, 15);
      final plan = TransferBalanceTransactionPlan(
        leftWallet: left,
        rightWallet: right,
        amounts: amounts,
        leftTitle: 'left title',
        rightTitle: 'right title',
        note: 'transfer note',
        dateTime: date,
        objectiveLoanPk: 'loan-1',
      );
      final rightTransaction = plan.buildRightTransaction();
      final leftTransaction = plan.buildLeftTransaction();

      expect(rightTransaction.walletFk, 'cash');
      expect(rightTransaction.amount, -100);
      expect(rightTransaction.income, isFalse);
      expect(rightTransaction.categoryFk, '0');
      expect(rightTransaction.paid, isTrue);
      expect(rightTransaction.name, 'right title');
      expect(rightTransaction.note, 'transfer note');
      expect(
          rightTransaction.dateCreated, date.add(const Duration(seconds: 1)));
      expect(rightTransaction.pairedTransactionFk, isNull);
      expect(rightTransaction.objectiveLoanFk, isNull);

      expect(leftTransaction.walletFk, 'bank');
      expect(leftTransaction.amount, 100);
      expect(leftTransaction.income, isTrue);
      expect(leftTransaction.categoryFk, '0');
      expect(leftTransaction.paid, isTrue);
      expect(leftTransaction.name, 'left title');
      expect(leftTransaction.note, 'transfer note');
      expect(leftTransaction.dateCreated, date);
      expect(leftTransaction.pairedTransactionFk, isNull);
      expect(leftTransaction.objectiveLoanFk, 'loan-1');
    });
  });
}
