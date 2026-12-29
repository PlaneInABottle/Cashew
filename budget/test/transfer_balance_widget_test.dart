import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/navigationFramework.dart' show snackbarKey;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

TransactionWallet _wallet(String pk, String name, String currency, int order) {
  return TransactionWallet(
    walletPk: pk,
    name: name,
    dateCreated: DateTime(2026, 1, 1),
    order: order,
    currency: currency,
    decimals: 2,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;
  late AllWallets allWallets;
  late TransactionWallet bankWallet;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    defaults = await getDefaultPreferences();
  });

  setUp(() async {
    appStateSettings = Map<String, dynamic>.from(defaults);
    appStateSettings['selectedWalletPk'] = 'wallet-bank';
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 0.5,
    };
    database = FinanceDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    await database
        .into(database.wallets)
        .insert(_wallet('wallet-bank', 'Bank', 'usd', 0));
    await database
        .into(database.wallets)
        .insert(_wallet('wallet-cash', 'Cash', 'eur', 1));
    final wallets = await database.select(database.wallets).get();
    allWallets = AllWallets(
      list: wallets,
      indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
    );
    bankWallet =
        wallets.singleWhere((wallet) => wallet.walletPk == 'wallet-bank');
  });

  tearDown(() async {
    await database.close();
  });

  Widget buildApp({required Widget popup}) {
    return EasyLocalization(
      key: const ValueKey('easy-transfer-test'),
      supportedLocales: const [Locale('en'), Locale('tr')],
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
            builder: (context, child) => Stack(
              children: [
                Positioned.fill(child: child!),
                Positioned.fill(child: GlobalSnackbar(key: snackbarKey)),
              ],
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('open-transfer'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            body: popup,
                          ),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> pumpDb(WidgetTester tester) async {
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> drainSnackbars(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> disposeTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Future<void> openPopup(WidgetTester tester, Widget popup) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(buildApp(popup: popup));
    await tester.pump();
    await tester.tap(find.byKey(const Key('open-transfer')));
    await pumpDb(tester);
  }

  testWidgets('legacy TRL wallet chip normalizes to TRY', (tester) async {
    await tester.runAsync(() async {
      await database
          .into(database.wallets)
          .insert(_wallet('wallet-trl', 'TRL', 'trl', 2));
      final wallets = await database.select(database.wallets).get();
      allWallets = AllWallets(
        list: wallets,
        indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
      );
    });
    await openPopup(
      tester,
      TransferBalancePopup(
        wallet: allWallets.indexedByPk['wallet-trl']!,
        allowEditWallet: false,
        initialAmount: 100,
      ),
    );
    expect(find.text('TRY'), findsOneWidget);
    expect(find.textContaining('TRL'), findsNothing);
    await disposeTree(tester);
  });

  testWidgets('source wallet determines the prefilled amount currency',
      (tester) async {
    final cashWallet = allWallets.indexedByPk['wallet-cash']!;
    await openPopup(
      tester,
      TransferBalancePopup(
        wallet: cashWallet,
        allowEditWallet: false,
        initialAmount: 100,
      ),
    );
    expect(find.byKey(const ValueKey('100.0eur')), findsOneWidget);
    expect(find.byKey(const ValueKey('100.0usd')), findsNothing);
    await disposeTree(tester);
  });

  testWidgets('title placeholder is distinct from the sheet title',
      (tester) async {
    await openPopup(
      tester,
      TransferBalancePopup(
        wallet: bankWallet,
        allowEditWallet: false,
        showAllEditDetails: true,
        initialAmount: 100,
      ),
    );
    expect(find.text('Transfer Balance'), findsOneWidget);
    expect(find.text('Title (optional)'), findsOneWidget);
    await disposeTree(tester);
  });

  testWidgets('rapid chooser and submit taps create one transfer pair',
      (tester) async {
    await openPopup(
      tester,
      TransferBalancePopup(
        wallet: bankWallet,
        allowEditWallet: false,
        initialAmount: 100,
      ),
    );

    final selectAccount = find.text('Select Account');
    expect(selectAccount, findsNWidgets(2));
    await tester.tap(selectAccount.last);
    await tester.tap(selectAccount.last, warnIfMissed: false);
    await pumpDb(tester);
    expect(find.text('Cash'), findsOneWidget);
    await tester.tap(find.text('Cash'));
    await pumpDb(tester);

    final transferAmount = find.text('Transfer Amount');
    expect(transferAmount, findsOneWidget);
    await tester.tap(transferAmount);
    await tester.tap(transferAmount, warnIfMissed: false);
    await pumpDb(tester);
    await pumpDb(tester);

    final rows = await tester.runAsync(
      () => database.select(database.transactions).get(),
    );
    expect(rows, hasLength(2));
    final cashRow = rows!.singleWhere((row) => row.walletFk == 'wallet-cash');
    final bankRow = rows.singleWhere((row) => row.walletFk == 'wallet-bank');
    expect(cashRow.amount, closeTo(50, 1e-9));
    expect(bankRow.amount, closeTo(-100, 1e-9));
    expect(bankRow.pairedTransactionFk, cashRow.transactionPk);
    expect(cashRow.pairedTransactionFk, isNull);

    await drainSnackbars(tester);
    await disposeTree(tester);
  });

  testWidgets('missing rate is localized, preserves amount, and retry succeeds',
      (tester) async {
    appStateSettings['cachedCurrencyExchange'] = {};
    await openPopup(
      tester,
      TransferBalancePopup(
        wallet: bankWallet,
        allowEditWallet: false,
        initialAmount: 50,
      ),
    );

    await tester.tap(find.text('Select Account').last);
    await pumpDb(tester);
    await tester.tap(find.text('Cash'));
    await pumpDb(tester);

    expect(find.text('Change currency'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    await tester.tap(find.text('Transfer Amount'));
    await pumpDb(tester);
    expect(find.text('No market rate is available for USD → EUR.'),
        findsOneWidget);
    expect(
      find.textContaining(
          'Select an entry to set a custom exchange rate. Note: All exchange rate calculations use USD as a reference.'),
      findsOneWidget,
    );
    expect(find.textContaining('Tap to open exchange rates.'), findsOneWidget);
    expect(
      await tester.runAsync(
        () => database.select(database.transactions).get(),
      ),
      isEmpty,
    );
    expect(find.text('Transfer Amount'), findsOneWidget);

    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 0.5,
    };
    await tester.tap(find.text('Transfer Amount'));
    await pumpDb(tester);
    await pumpDb(tester);

    final rows = await tester.runAsync(
      () => database.select(database.transactions).get(),
    );
    expect(rows, hasLength(2));
    expect(
      rows!.singleWhere((row) => row.walletFk == 'wallet-cash').amount,
      closeTo(25, 1e-9),
    );
    expect(
      rows.singleWhere((row) => row.walletFk == 'wallet-bank').amount,
      closeTo(-50, 1e-9),
    );

    await drainSnackbars(tester);
    await disposeTree(tester);
  });

  testWidgets('input currency preview and amount survive same-account error',
      (tester) async {
    await openPopup(
      tester,
      TransferBalancePopup(
        wallet: bankWallet,
        allowEditWallet: false,
        initialAmount: 100,
      ),
    );

    await tester.tap(find.textContaining('100'));
    await pumpDb(tester);
    expect(find.text('Select Currency'), findsOneWidget);
    await tester.tap(find.text('EUR').first);
    await pumpDb(tester);
    expect(find.textContaining('100'), findsOneWidget);

    await tester.tap(find.text('Select Account').last);
    await pumpDb(tester);
    await tester.tap(find.text('Bank').last);
    await pumpDb(tester);
    await tester.tap(find.text('Transfer Amount'));
    await pumpDb(tester);
    expect(find.text('Same Accounts'), findsOneWidget);
    expect(
      await tester.runAsync(
        () => database.select(database.transactions).get(),
      ),
      isEmpty,
    );
    expect(find.textContaining('100'), findsOneWidget);

    await tester.tap(find.text('Bank\nUSD').last);
    await pumpDb(tester);
    await tester.tap(find.text('Cash').last);
    await pumpDb(tester);
    await tester.tap(find.text('Transfer Amount'));
    await pumpDb(tester);
    await pumpDb(tester);

    final rows = await tester.runAsync(
      () => database.select(database.transactions).get(),
    );
    expect(rows, hasLength(2));
    expect(
      rows!.singleWhere((row) => row.walletFk == 'wallet-bank').amount,
      closeTo(-200, 1e-9),
    );
    expect(
      rows.singleWhere((row) => row.walletFk == 'wallet-cash').amount,
      closeTo(100, 1e-9),
    );

    await drainSnackbars(tester);
    await disposeTree(tester);
  });
}
