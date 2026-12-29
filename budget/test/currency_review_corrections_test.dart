import 'dart:async';
import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/homePage/homePageCreditDebts.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/currencyLocalization.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/exchangeRate.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/transferBalance.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/currencyConvertedStreamBuilder.dart';
import 'package:budget/widgets/transactionsAmountBox.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

TransactionWallet _wallet(
  String pk,
  String currency, {
  int decimals = 2,
  int order = 0,
}) {
  return TransactionWallet(
    walletPk: pk,
    name: pk.toUpperCase(),
    colour: '4CAF50',
    iconName: null,
    dateCreated: DateTime(2025),
    dateTimeModified: null,
    order: order,
    currency: currency,
    currencyFormat: null,
    decimals: decimals,
  );
}

AllWallets _allWallets(List<TransactionWallet> wallets) {
  return AllWallets(
    list: wallets,
    indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
  );
}

Widget _localizedApp({
  required AllWallets wallets,
  required Widget home,
  Locale locale = const Locale('en'),
}) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('tr')],
    path: 'assets/translations/generated',
    fallbackLocale: const Locale('en'),
    startLocale: locale,
    saveLocale: false,
    assetLoader: const FileAssetLoader(),
    useFallbackTranslations: true,
    child: Builder(
      builder: (context) => StreamProvider<AllWallets>.value(
        value: Stream<AllWallets>.value(wallets),
        initialData: wallets,
        child: MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          ),
          home: home,
        ),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
}

class _DelayedBudgetDatabase extends FinanceDatabase {
  _DelayedBudgetDatabase() : super(NativeDatabase.memory());

  final List<StreamController<List<CategoryWithTotal>>> categoryControllers =
      [];
  final List<StreamController<double?>> ghostControllers = [];

  @override
  Stream<List<CategoryWithTotal>>
      watchTotalSpentInEachCategoryInTimeRangeFromCategories({
    required AllWallets allWallets,
    required DateTime start,
    required DateTime end,
    required List<String>? categoryFks,
    required List<String>? categoryFksExclude,
    required List<BudgetTransactionFilters>? budgetTransactionFilters,
    required List<String>? memberTransactionFilters,
    String? member,
    String? onlyShowTransactionsBelongingToBudgetPk,
    Budget? budget,
    bool allTime = false,
    List<String>? walletPks,
    bool? isIncome = null,
    bool followCustomPeriodCycle = false,
    String? mainCategoryPkIfSubCategories,
    bool includeAllSubCategories = false,
    bool countUnassignedTransactions = false,
    String cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
    bool paidOnly = true,
  }) {
    final controller = StreamController<List<CategoryWithTotal>>();
    categoryControllers.add(controller);
    return controller.stream;
  }

  @override
  Stream<double?> watchTotalOfBudget({
    required AllWallets allWallets,
    required DateTime start,
    required DateTime end,
    required List<String>? categoryFks,
    required List<String>? categoryFksExclude,
    required List<BudgetTransactionFilters>? budgetTransactionFilters,
    required List<String>? memberTransactionFilters,
    String? member,
    String? onlyShowTransactionsBelongingToBudgetPk,
    Budget? budget,
    bool allTime = false,
    List<String>? walletPks,
    bool? isIncome = null,
    bool followCustomPeriodCycle = false,
    String? mainCategoryPkIfSubCategories,
    String cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
    bool paidOnly = true,
  }) {
    final controller = StreamController<double?>();
    ghostControllers.add(controller);
    return controller.stream;
  }
}

class _CreditDebtSummaryDatabase extends FinanceDatabase {
  _CreditDebtSummaryDatabase() : super(NativeDatabase.memory());

  final List<StreamController<TotalWithCount?>> creditControllers = [];
  final List<StreamController<TotalWithCount?>> offsetControllers = [];

  @override
  Stream<TotalWithCount?> watchTotalWithCountOfCreditDebt({
    required AllWallets allWallets,
    required bool? isCredit,
    String? searchString,
    bool followCustomPeriodCycle = false,
    String? cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
    required int? selectedTab,
  }) {
    final controller = StreamController<TotalWithCount?>();
    creditControllers.add(controller);
    return controller.stream;
  }

  @override
  Stream<TotalWithCount?> watchTotalWithCountOfCreditDebtLongTermLoansOffset({
    required AllWallets allWallets,
    required bool? isCredit,
    String? searchString,
    bool followCustomPeriodCycle = false,
    String? cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
    required int? selectedTab,
  }) {
    final controller = StreamController<TotalWithCount?>();
    offsetControllers.add(controller);
    return controller.stream;
  }
}

Budget _budget(
  DateTime now, {
  bool income = false,
  List<String>? memberTransactionFilters,
}) {
  return Budget(
    budgetPk: 'budget-1',
    name: 'Monthly',
    amount: 500,
    startDate: now.subtract(const Duration(days: 1)),
    endDate: now.add(const Duration(days: 1)),
    categoryFks: null,
    categoryFksExclude: null,
    income: income,
    archived: false,
    addedTransactionsOnly: false,
    periodLength: 1,
    reoccurrence: BudgetReoccurence.custom,
    dateCreated: now,
    pinned: true,
    order: 0,
    walletFk: 'wallet-usd',
    memberTransactionFilters: memberTransactionFilters,
    isAbsoluteSpendingLimit: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Map<String, dynamic> defaultSettings = {};

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    await loadLanguageNamesJSON();
    defaultSettings = await getDefaultPreferences();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = jsonDecode(jsonEncode(defaultSettings));
    appStateSettings['previewDemo'] = true;
    appStateSettings['customNumberFormat'] = true;
    appStateSettings['numberFormatDecimal'] = '.';
    appStateSettings['numberFormatDelimiter'] = ',';
    appStateSettings['numberFormatCurrencyFirst'] = true;
    appStateSettings['numberCountUpAnimation'] = true;
    appStateSettings['batterySaver'] = false;
    appStateSettings['percentagePrecision'] = 2;
    appStateSettings['selectedWalletPk'] = 'wallet-usd';
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 2,
      'try': 50,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-28';
    appStateSettings['customCurrencyAmounts'] = <String, dynamic>{};
    appStateSettings['showTotalSpentForBudget'] = false;
  });

  test('custom uppercase currency key survives snapshot lookup comparison and display',
      () async {
    final wallets = _allWallets([
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-altin', 'ALTIN', order: 1),
    ]);
    final settings = <String, dynamic>{
      'selectedWalletPk': 'wallet-usd',
      'customCurrencyAmounts': <String, dynamic>{'ALTIN': 7.5},
      'cachedCurrencyExchange': <String, dynamic>{'usd': 1, 'try': 50},
    };

    expect(normalizedCurrencyRateMap({'ALTIN': 7.5}), {'ALTIN': 7.5});
    expect(normalizedCurrencyRateMap({'trl': 2, 'TRY': 3})['try'], 3);
    final legacyLiraSettings = <String, dynamic>{
      'cachedCurrencyExchange': <String, dynamic>{
        'trl': 51626794.49,
        'try': 51.62679449,
      },
    };
    expect(exchangeRateFor('trl', legacyLiraSettings), 51.62679449);
    expect(
      displayedExchangeRateFor('trl', legacyLiraSettings),
      51.62679449,
    );
    expect(currencyRateMapsEqual({'ALTIN': 7.5}, {'ALTIN': 7.5}), isTrue);
    expect(currencyRateMapsEqual({'ALTIN': 7.5}, {'ALTIN': 8}), isFalse);

    final snapshot =
        CurrencyConversionSnapshot.capture(wallets, settings: settings);
    expect(snapshot.settings['customCurrencyAmounts'], {'ALTIN': 7.5});
    expect(snapshot.rates['ALTIN'], 7.5);
    expect(exchangeRateFor('ALTIN', snapshot.settings), 7.5);
    expect(displayedExchangeRateFor('ALTIN', snapshot.settings), 7.5);
    expect(displayedExchangeRateFor('ALTIN', settings), 7.5);
    expect(
      amountRatioToPrimaryCurrency(wallets, 'ALTIN',
          appStateSettingsPassed: snapshot.settings),
      closeTo(1 / 7.5, 1e-9),
    );

    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('wallet-usd'),
          name: 'USD',
          order: 0,
          currency: const Value('usd'),
          decimals: const Value(2),
        ));
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('wallet-altin'),
          name: 'ALTIN',
          order: 1,
          currency: const Value('ALTIN'),
          decimals: const Value(2),
        ));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'gold',
          amount: -75,
          note: '',
          categoryFk: 'cat',
          walletFk: const Value('wallet-altin'),
          dateCreated: Value(DateTime(2026, 1, 1)),
          paid: const Value(true),
          income: const Value(false),
        ));
    appStateSettings['selectedWalletPk'] = 'wallet-usd';
    appStateSettings['customCurrencyAmounts'] = <String, dynamic>{'ALTIN': 7.5};
    appStateSettings['cachedCurrencyExchange'] =
        <String, dynamic>{'usd': 1, 'try': 50};
    final convertedTotal = await db.watchTotalWithCountOfWallet(
      isIncome: null,
      allWallets: _allWallets(await db.getAllWallets()),
      followCustomPeriodCycle: false,
      searchFilters: SearchFilters(walletPks: ['wallet-altin']),
    ).first;
    expect(convertedTotal?.total, closeTo(-10, 1e-9));

    final plan = planTransferBalanceAmounts(
      enteredAmount: 10,
      inputCurrency: 'ALTIN',
      fromCurrency: 'usd',
      toCurrency: 'ALTIN',
      settings: const {
        'customCurrencyAmounts': {'ALTIN': 5},
        'cachedCurrencyExchange': {'usd': 1},
      },
    );
    expect(plan.isSuccess, isTrue);
    expect(plan.amounts!.fromAmount, closeTo(-2, 1e-9));
    expect(plan.amounts!.toAmount, closeTo(10, 1e-9));
  });

  testWidgets(
      'budget stream key refreshes on type and filter changes without stale polarity',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = _DelayedBudgetDatabase();
    addTearDown(db.close);
    database = db;
    appStateSettings['appAnimations'] = AppAnimations.disabled.index;
    final wallets = [
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-try', 'try', order: 1),
    ];
    final allWallets = _allWallets(wallets);
    final now = DateTime.now();
    final category = TransactionCategory(
      categoryPk: 'cat',
      name: 'Food',
      colour: '4CAF50',
      iconName: 'category.png',
      emojiIconName: null,
      dateCreated: now,
      order: 0,
      income: false,
    );

    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BudgetContainer(budget: _budget(now), dateForRange: now),
        ),
      ),
    ));
    await tester.pump();
    expect(db.categoryControllers, hasLength(1));
    expect(db.ghostControllers, hasLength(1));
    db.categoryControllers.first.add([
      CategoryWithTotal(
        category: category,
        total: -100,
        transactionCount: 1,
      ),
    ]);
    db.ghostControllers.first.add(0);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('\$400'), findsWidgets);

    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BudgetContainer(
            budget: _budget(now, income: true),
            dateForRange: now,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(db.categoryControllers, hasLength(2));
    expect(db.ghostControllers, hasLength(2));
    expect(find.textContaining('\$400'), findsNothing);
    expect(find.textContaining('\$250'), findsNothing);

    db.categoryControllers[1].add([
      CategoryWithTotal(
        category: category,
        total: 250,
        transactionCount: 1,
      ),
    ]);
    db.ghostControllers[1].add(0);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('\$250'), findsWidgets);
    expect(find.textContaining('\$400'), findsNothing);

    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BudgetContainer(
            budget: _budget(now, income: true, memberTransactionFilters: ['m']),
            dateForRange: now,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(db.categoryControllers, hasLength(3));
    expect(db.ghostControllers, hasLength(3));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('converted summary page refreshes with snapshot factory on rate change',
      (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = _CreditDebtSummaryDatabase();
    addTearDown(db.close);
    database = db;
    final wallets = [
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-try', 'try', order: 1),
    ];
    await tester.pumpWidget(_localizedApp(
      wallets: _allWallets(wallets),
      home: Scaffold(body: HomePageCreditDebts()),
    ));
    await tester.pump();
    expect(db.creditControllers, hasLength(2));
    expect(db.offsetControllers, hasLength(2));
    db.creditControllers[0].add(TotalWithCount(total: 100, count: 1));
    db.offsetControllers[0].add(TotalWithCount(total: 0, count: 0));
    db.creditControllers[1].add(TotalWithCount(total: 200, count: 1));
    db.offsetControllers[1].add(TotalWithCount(total: 0, count: 0));
    await _settle(tester);
    expect(find.textContaining('\$100'), findsWidgets);
    expect(find.textContaining('\$200'), findsWidgets);

    appStateSettings['selectedWalletPk'] = 'wallet-try';
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'try': 60,
    };
    currencySettingsVersion.value++;
    await tester.pump();
    expect(db.creditControllers, hasLength(4));
    expect(db.offsetControllers, hasLength(4));
    expect(find.textContaining('\$100'), findsWidgets);

    db.creditControllers[2].add(TotalWithCount(total: 6000, count: 1));
    db.offsetControllers[2].add(TotalWithCount(total: 0, count: 0));
    db.creditControllers[3].add(TotalWithCount(total: 12000, count: 1));
    db.offsetControllers[3].add(TotalWithCount(total: 0, count: 0));
    await _settle(tester);
    expect(find.textContaining('₺6,000'), findsWidgets);
    expect(find.textContaining('₺12,000'), findsWidgets);
    expect(find.textContaining('\$100'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
      'direct amount box keeps fixed unit and does not re-listen old streams',
      (tester) async {
    int listenCount = 0;
    final controller = StreamController<TotalWithCount?>(
      onListen: () => listenCount++,
    );
    addTearDown(controller.close);
    final allWallets = _allWallets([
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-eur', 'eur', order: 1),
      _wallet('wallet-try', 'try', order: 2),
    ]);
    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SizedBox(
          width: 240,
          child: TransactionsAmountBox(
            label: 'Fixed',
            currencyKey: 'try',
            totalWithCountStream: controller.stream,
            textColor: Colors.black,
            absolute: true,
          ),
        ),
      ),
    ));
    await tester.pump();
    controller.add(TotalWithCount(total: 100, count: 1));
    await tester.pump();
    await _settle(tester);
    expect(listenCount, 1);
    expect(find.textContaining('₺100'), findsOneWidget);

    appStateSettings['selectedWalletPk'] = 'wallet-eur';
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 1, 'try': 50};
    currencySettingsVersion.value++;
    await tester.pump();
    expect(listenCount, 1);
    expect(find.textContaining('₺100'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);

    controller.add(TotalWithCount(total: 200, count: 2));
    await tester.pump();
    await _settle(tester);
    expect(find.textContaining('₺200'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
      'converted stream error shows localized retry and ignores stale generations',
      (tester) async {
    final first = StreamController<String>();
    final second = StreamController<String>();
    int calls = 0;
    final allWallets = _allWallets([_wallet('wallet-usd', 'usd')]);
    final snapshot = CurrencyConversionSnapshot.capture(allWallets);

    await tester.pumpWidget(_localizedApp(
      locale: const Locale('tr'),
      wallets: allWallets,
      home: Scaffold(
        body: CurrencyConvertedStreamBuilder<String>(
          snapshot: snapshot,
          streamKey: 'test',
          streamFactory: (_) {
            calls++;
            return calls == 1 ? first.stream : second.stream;
          },
          builder: (context, data, dataSnapshot, hasData) => hasData
              ? Text('data:$data')
              : const Text('loading'),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('loading'), findsOneWidget);

    first.add('first');
    await tester.pump();
    expect(find.text('data:first'), findsOneWidget);

    first.addError(StateError('SQLITE_CORRUPT hidden'));
    await tester.pump();
    await tester.pump();
    expect(find.text('data:first'), findsNothing);
    expect(find.byKey(const Key('currency-converted-stream-error')),
        findsOneWidget);
    expect(
      find.text('İşlemler yüklenemedi. Lütfen tekrar dene.'),
      findsOneWidget,
    );
    expect(find.textContaining('SQLITE_CORRUPT'), findsNothing);
    expect(find.text('Tekrar dene'), findsOneWidget);

    await tester.tap(find.byKey(const Key('currency-converted-stream-retry')));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.byKey(const Key('currency-converted-stream-error')),
        findsNothing);

    first.add('stale');
    first.addError(StateError('stale'));
    await tester.pump();
    await tester.pump();
    expect(find.text('data:stale'), findsNothing);
    expect(find.byKey(const Key('currency-converted-stream-error')),
        findsNothing);

    second.add('second');
    await tester.pump();
    await tester.pump();
    expect(find.text('data:second'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
    unawaited(first.close());
    unawaited(second.close());
  });
}
