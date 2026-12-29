import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/moneyFormat.dart';
import 'package:budget/widgets/transactionEntry/transactionEntryAmount.dart';
import 'package:drift/drift.dart' show Value;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    defaults = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = Map<String, dynamic>.from(defaults);
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 0.5};
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-20';
  });

  TransactionCategory category(String pk) => TransactionCategory(
        categoryPk: pk,
        name: 'Food',
        dateCreated: DateTime(2026, 12, 28),
        order: 0,
        income: false,
      );

  bool allowed({
    TransactionCategory? selectedCategory,
    bool transferBalancePopup = false,
    bool selectedIncome = false,
    TransactionSpecialType? selectedType,
    bool addedToLoanObjective = false,
    bool hasPairedTransaction = false,
    String? walletCode = 'try',
  }) {
    return canUseForeignExpenseFor(
      transferBalancePopup: transferBalancePopup,
      selectedIncome: selectedIncome,
      selectedType: selectedType,
      addedToLoanObjective: addedToLoanObjective,
      category: selectedCategory,
      hasPairedTransaction: hasPairedTransaction,
      walletCode: walletCode,
    );
  }

  test('foreign amounts keep fixed precision for 3-decimal currencies', () {
    final short = convertForeignAmountToMoney(
      12.5,
      currencyKey: 'kwd',
      decimals: 3,
      localeOverride: 'en-US',
    );
    final whole = convertForeignAmountToMoney(
      50000,
      currencyKey: 'kwd',
      decimals: 3,
      localeOverride: 'en-US',
    );
    expect(short, contains('12.500'));
    expect(whole, contains('50,000.000'));
  });

  test('foreign currency action waits for a valid non-transfer category', () {
    expect(allowed(selectedCategory: null), isFalse);
    expect(allowed(selectedCategory: category('0')), isFalse);
    expect(allowed(selectedCategory: category('cat-1')), isTrue);
    expect(
      allowed(
        selectedCategory: category('cat-1'),
        selectedType: TransactionSpecialType.upcoming,
      ),
      isFalse,
    );
    expect(
      allowed(selectedCategory: category('cat-1'), selectedIncome: true),
      isFalse,
    );
    expect(
      allowed(
        selectedCategory: category('cat-1'),
        transferBalancePopup: true,
      ),
      isFalse,
    );
    expect(
      allowed(selectedCategory: category('cat-1'), hasPairedTransaction: true),
      isFalse,
    );
    expect(allowed(selectedCategory: category('cat-1'), walletCode: null),
        isFalse);
  });

  test('wallet, merge and bulk move errors explain the foreign currency block',
      () {
    final en = jsonDecode(
      File('assets/translations/generated/en.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final tr = jsonDecode(
      File('assets/translations/generated/tr.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final keys = [
      'fx-wallet-currency-incompatible',
      'fx-wallet-merge-incompatible',
      'fx-bulk-move-incompatible',
    ];
    for (final key in keys) {
      expect(en[key], isNotEmpty, reason: 'en missing $key');
      expect(tr[key], isNotEmpty, reason: 'tr missing $key');
      expect(en[key], isNot(equals(en['fx-incompatible'])));
      expect(tr[key], isNot(equals(tr['fx-incompatible'])));
      expect(en[key].toLowerCase(), contains('foreign currency details'));
      expect(en[key].toLowerCase(), contains('remove'));
    }
  });

  Widget buildAmountApp(Widget child, AllWallets allWallets) {
    return EasyLocalization(
      key: const ValueKey('easy-fx-display'),
      supportedLocales: const [Locale('en')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => Provider<AllWallets>.value(
          value: allWallets,
          child: MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
            ),
            home: Scaffold(body: child),
          ),
        ),
      ),
    );
  }

  testWidgets('foreign original renders with other currency and avoids repeats',
      (tester) async {
    final usd = TransactionWallet(
      walletPk: 'wallet-usd',
      name: 'Bank',
      dateCreated: DateTime(2026, 1, 1),
      order: 0,
      currency: 'usd',
      decimals: 2,
    );
    final eur = TransactionWallet(
      walletPk: 'wallet-eur',
      name: 'Euro',
      dateCreated: DateTime(2026, 1, 1),
      order: 1,
      currency: 'eur',
      decimals: 2,
    );
    final allWallets = AllWallets(
      list: [usd, eur],
      indexedByPk: {'wallet-usd': usd, 'wallet-eur': eur},
    );
    appStateSettings['selectedWalletPk'] = 'wallet-eur';
    final tx = Transaction(
      transactionPk: 'tx-1',
      name: 'Hotel',
      amount: -105,
      note: '',
      categoryFk: 'cat-1',
      walletFk: 'wallet-usd',
      dateCreated: DateTime(2026, 12, 28),
      income: false,
      paid: true,
      skipPaid: false,
      foreignAmount: 100,
      foreignCurrency: 'cad',
      exchangeWalletCurrency: 'usd',
      exchangeRate: 1.05,
      exchangeConfirmedAt: null,
    );
    await tester.pumpWidget(buildAmountApp(
      TransactionEntryAmount(
        transaction: tx,
        showOtherCurrency: true,
        unsetCustomCurrency: false,
      ),
      allWallets,
    ));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const Key('transaction-foreign-original')), findsOneWidget);
    expect(find.textContaining('100.00 CAD'), findsWidgets);
    expect(find.textContaining('105.00 USD'), findsWidgets);

    final duplicate = tx.copyWith(
      foreignAmount: const Value(105),
      foreignCurrency: const Value('usd'),
    );
    await tester.pumpWidget(buildAmountApp(
      TransactionEntryAmount(
        transaction: duplicate,
        showOtherCurrency: true,
        unsetCustomCurrency: false,
      ),
      allWallets,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('transaction-foreign-original')), findsNothing);
    expect(find.textContaining('105.00 USD'), findsOneWidget);
  });
}
