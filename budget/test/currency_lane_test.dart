import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:async/async.dart';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/pages/homePage/homePageWalletSwitcher.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/countNumber.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionsAmountBox.dart';
import 'package:budget/widgets/walletEntry.dart';
import 'package:budget/widgets/watchAllWallets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

TransactionWallet _wallet(
  String pk,
  String currency, {
  int decimals = 2,
  int order = 0,
  List<HomePageWidgetDisplay>? displays,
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
    homePageWidgetDisplay: displays,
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
}) {
  return EasyLocalization(
    supportedLocales: const [Locale('en')],
    path: 'assets/translations/generated',
    fallbackLocale: const Locale('en'),
    startLocale: const Locale('en'),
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

  final List<StreamController<List<CategoryWithTotal>>> categoryControllers = [];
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

  testWidgets('signed account balances use theme colors even without arrows',
      (tester) async {
    final wallet = _wallet('wallet-usd', 'usd');
    appStateSettings['accountColorfulAmountsWithArrows'] = false;
    for (final brightness in Brightness.values) {
      final theme = ThemeData(brightness: brightness);
      final palette = getAppColors(
          brightness: brightness, themeData: theme, accentColor: Colors.blue);
      await tester.pumpWidget(_localizedApp(
        wallets: _allWallets([wallet]),
        home: Theme(
          data: theme.copyWith(extensions: [palette]),
          child: Scaffold(
            body: Column(children: [
              for (final amount in [1.0, -1.0, -0.004])
                AmountAccount(
                  walletWithDetails:
                      WalletWithDetails(wallet: wallet, totalSpent: amount),
                  textAlign: TextAlign.start,
                  fontSize: 16,
                ),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final amounts = tester.widgetList<TextFont>(find.byType(TextFont));
      expect(amounts.map((w) => w.textColor), [
        palette.colors['incomeAmount'],
        palette.colors['expenseAmount'],
        palette.colors['black'],
      ]);
    }
  });

  test('upcoming cash flow separates offsetting amounts across wallets',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.categories).insert(CategoriesCompanion.insert(
          categoryPk: const Value('cat'),
          name: 'Food',
          order: 0,
        ));
    final wallets = _allWallets([
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-try', 'try', order: 1),
    ]);
    for (final amount in [10.0, -500.0, -20.0]) {
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
            name: 'scheduled',
            amount: amount,
            note: '',
            categoryFk: 'cat',
            walletFk: Value(amount > 0 ? 'wallet-usd' : 'wallet-try'),
            dateCreated: Value(DateTime.now().add(const Duration(days: 2))),
            type: const Value(TransactionSpecialType.upcoming),
            paid: Value(amount == -20),
            income: Value(amount > 0),
          ));
    }
    final result = await db
        .watchTotalWithCountOfUpcomingOverdue(
          allWallets: wallets,
          isOverdueTransactions: false,
        )
        .first;
    expect(result!.count, 2);
    expect(result.total, 0);
    expect(result.income, 10);
    expect(result.expense, 10);
  });

  testWidgets('narrow upcoming card keeps both amounts when net is zero',
      (tester) async {
    await tester.pumpWidget(_localizedApp(
      wallets: _allWallets([_wallet('wallet-usd', 'usd')]),
      home: Scaffold(
        body: SizedBox(
          width: 140,
          child: TransactionsAmountBox(
            label: 'Upcoming',
            absolute: false,
            showCashFlow: true,
            textColor: Colors.black,
            totalWithCountStream: Stream.value(
              TotalWithCount(total: 0, count: 2, income: 10, expense: 10),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final labels = tester.widgetList<TextFont>(find.byType(TextFont));
    expect(labels.map((w) => w.text),
        containsAll([r'Income: $10', r'Expense: $10']));
  });

  test('captured settings drive delayed table emissions and rates', () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final date = DateTime(2026, 1, 1);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('wallet-usd'),
          name: 'USD',
          order: 0,
          currency: const Value('usd'),
          decimals: const Value(2),
        ));
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('wallet-try'),
          name: 'TRY',
          order: 1,
          currency: const Value('try'),
          decimals: const Value(2),
        ));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'first',
          amount: -100,
          note: '',
          categoryFk: 'cat',
          walletFk: const Value('wallet-try'),
          dateCreated: Value(date),
          paid: const Value(true),
          income: const Value(false),
        ));
    final wallets = await db.getAllWallets();
    final allWallets = _allWallets(wallets);
    final passedSettings = <String, dynamic>{
      'selectedWalletPk': 'wallet-usd',
      'cachedCurrencyExchange': {'usd': 1, 'try': 50},
      'customCurrencyAmounts': <String, dynamic>{},
    };
    final queue = StreamQueue<double?>(
      db.getTotalBeforeStartDateInTimeRangeFromCategories(
        DateTime(2026, 2, 1),
        const [],
        true,
        true,
        null,
        null,
        null,
        allWallets: allWallets,
        appStateSettingsPassed: passedSettings,
      ),
    );
    addTearDown(queue.cancel);
    expect(await queue.next.timeout(const Duration(seconds: 5)),
        closeTo(-2, 1e-9));

    appStateSettings['selectedWalletPk'] = 'wallet-try';
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'try': 60};
    (passedSettings['cachedCurrencyExchange'] as Map)['try'] = 999;
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'second',
          amount: -100,
          note: '',
          categoryFk: 'cat',
          walletFk: const Value('wallet-try'),
          dateCreated: Value(date.add(const Duration(days: 1))),
          paid: const Value(true),
          income: const Value(false),
        ));
    expect(await queue.next.timeout(const Duration(seconds: 5)),
        closeTo(-4, 1e-9));

    appStateSettings['selectedWalletPk'] = 'wallet-usd';
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'try': 50};
    final liveQueue = StreamQueue<double?>(
      db.watchTotalNetBeforeStartDate(
        searchFilters: null,
        allWallets: allWallets,
        startDate: DateTime(2026, 2, 1),
        isIncome: null,
      ),
    );
    addTearDown(liveQueue.cancel);
    final capturedAfterStart =
        await liveQueue.next.timeout(const Duration(seconds: 5));
    appStateSettings['selectedWalletPk'] = 'wallet-try';
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'try': 70};
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'third',
          amount: -70,
          note: '',
          categoryFk: 'cat',
          walletFk: const Value('wallet-try'),
          dateCreated: Value(date.add(const Duration(days: 2))),
          paid: const Value(true),
          income: const Value(false),
        ));
    final nextCaptured =
        await liveQueue.next.timeout(const Duration(seconds: 5));
    expect(nextCaptured! - capturedAfterStart!, closeTo(-1.4, 1e-9));
  });

  test('merged currency rows normalize code and choose max decimals', () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('wallet-trl'),
          name: 'Lira legacy',
          order: 0,
          currency: const Value('trl'),
          decimals: const Value(0),
        ));
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('wallet-try'),
          name: 'Lira',
          order: 1,
          currency: const Value('try'),
          decimals: const Value(2),
        ));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'legacy spend',
          amount: -10,
          note: '',
          categoryFk: 'cat',
          walletFk: const Value('wallet-trl'),
          dateCreated: Value(DateTime(2025, 1, 1)),
          paid: const Value(true),
          income: const Value(false),
        ));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'modern spend',
          amount: -25,
          note: '',
          categoryFk: 'cat',
          walletFk: const Value('wallet-try'),
          dateCreated: Value(DateTime(2025, 1, 2)),
          paid: const Value(true),
          income: const Value(false),
        ));
    final merged = await db
        .watchAllWalletsWithDetails(mergeLikeCurrencies: true)
        .first;
    expect(merged, hasLength(1));
    expect(merged.single.wallet.currency, 'try');
    expect(merged.single.wallet.decimals, 2);
    expect(merged.single.totalSpent, -35);
    expect(merged.single.numberTransactions, 2);
    expect(normalizedCurrencyRateMap({'trl': 2, 'TRY': 3})['try'], 3);
  });

  testWidgets('CountNumber snaps for conversion changes and animates same unit',
      (tester) async {
    final values = <double>[];
    Future<void> show(double target, String key, {bool reduced = false}) async {
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Provider<AllWallets>.value(
          value: _allWallets([_wallet('wallet-usd', 'usd')]),
          child: Directionality(
            textDirection: ui.TextDirection.ltr,
            child: CountNumber(
              count: target,
              decimals: 2,
              conversionKey: key,
              textBuilder: (value) {
                values.add(value);
                return Text(value.toStringAsFixed(2));
              },
            ),
          ),
        ),
      ));
    }

    await show(10, 'usd');
    await tester.pumpAndSettle();
    expect(values.last, 10);

    await show(20, 'usd');
    await tester.pump(const Duration(milliseconds: 80));
    expect(values.last, inExclusiveRange(10, 20));
    await tester.pumpAndSettle();
    expect(values.last, 20);

    await show(500, 'try');
    await tester.pump();
    expect(values.last, 500);
    await tester.pump(const Duration(milliseconds: 50));
    expect(values.last, 500);

    await show(600, 'try');
    await tester.pump(const Duration(milliseconds: 80));
    expect(values.last, inExclusiveRange(500, 600));
    await tester.pumpAndSettle();
    expect(values.last, 600);

    await show(700, 'eur', reduced: true);
    expect(values.last, 700);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('amount box keeps delayed unit transition consistent and stable',
      (tester) async {
    appStateSettings['selectedWalletPk'] = 'wallet-usd';
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'try': 50};
    final wallets = [
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-try', 'try', order: 1),
    ];
    final allWallets = _allWallets(wallets);
    final controllers = <StreamController<TotalWithCount?>>[];
    Stream<TotalWithCount?> factory(CurrencyConversionSnapshot snapshot) {
      final controller = StreamController<TotalWithCount?>();
      controllers.add(controller);
      return controller.stream;
    }

    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SizedBox(
          width: 240,
          child: TransactionsAmountBox(
            label: 'Net',
            streamKey: 'net',
            streamFactory: factory,
            textColor: Colors.black,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(controllers, hasLength(1));
    controllers.first.add(TotalWithCount(total: 10, count: 1));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('\$10'), findsOneWidget);
    final initialHeight =
        tester.getSize(find.byType(TransactionsAmountBox)).height;

    appStateSettings['selectedWalletPk'] = 'wallet-try';
    currencySettingsVersion.value++;
    await tester.pump();
    expect(controllers, hasLength(2));
    expect(find.text('\$10'), findsOneWidget);
    expect(find.textContaining('₺'), findsNothing);
    expect(tester.getSize(find.byType(TransactionsAmountBox)).height,
        initialHeight);

    controllers.first.add(TotalWithCount(total: 999, count: 9));
    await tester.pump();
    expect(find.text('\$10'), findsOneWidget);

    controllers[1].add(TotalWithCount(total: 500, count: 2));
    await tester.pump();
    await tester.pump();
    expect(find.text('₺500'), findsOneWidget);
    expect(tester.getSize(find.byType(TransactionsAmountBox)).height,
        initialHeight);

    controllers[1].add(TotalWithCount(total: 600, count: 3));
    await tester.pump();
    expect(find.text('₺600'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('₺600'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('budget keeps numerator denominator and symbol in one snapshot',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = _DelayedBudgetDatabase();
    addTearDown(db.close);
    database = db;
    final wallets = [
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-try', 'try', order: 1),
    ];
    final allWallets = _allWallets(wallets);
    final now = DateTime.now();
    final budget = Budget(
      budgetPk: 'budget-1',
      name: 'Monthly',
      amount: 500,
      startDate: now.subtract(const Duration(days: 1)),
      endDate: now.add(const Duration(days: 1)),
      categoryFks: null,
      categoryFksExclude: null,
      income: false,
      archived: false,
      addedTransactionsOnly: false,
      periodLength: 1,
      reoccurrence: BudgetReoccurence.custom,
      dateCreated: now,
      pinned: true,
      order: 0,
      walletFk: 'wallet-usd',
      isAbsoluteSpendingLimit: false,
    );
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

    appStateSettings['appAnimations'] = AppAnimations.disabled.index;
    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BudgetContainer(budget: budget, dateForRange: now),
        ),
      ),
    ));
    await tester.pump();
    expect(db.categoryControllers, hasLength(1));
    expect(db.ghostControllers, hasLength(1));
    db.categoryControllers.first.add([
      CategoryWithTotal(
        category: category,
        total: -2624.15,
        transactionCount: 1,
      ),
    ]);
    db.ghostControllers.first.add(0);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('524.83%'), findsWidgets);
    expect(find.textContaining('₺'), findsNothing);
    final initialHeight = tester.getSize(find.byType(BudgetContainer)).height;

    appStateSettings['selectedWalletPk'] = 'wallet-try';
    currencySettingsVersion.value++;
    await tester.pump();
    expect(db.categoryControllers, hasLength(2));
    expect(db.ghostControllers, hasLength(2));
    expect(find.textContaining('524.83%'), findsWidgets);
    expect(find.textContaining('₺'), findsNothing);
    expect(tester.getSize(find.byType(BudgetContainer)).height, initialHeight);

    db.categoryControllers[1].add([
      CategoryWithTotal(
        category: category,
        total: -131207.5,
        transactionCount: 1,
      ),
    ]);
    await tester.pump();
    expect(find.textContaining('524.83%'), findsWidgets);
    expect(find.textContaining('₺'), findsNothing);

    db.ghostControllers[1].add(0);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('524.83%'), findsWidgets);
    expect(find.textContaining('₺'), findsWidgets);
    expect(find.textContaining('\$'), findsNothing);
    expect(tester.getSize(find.byType(BudgetContainer)).height,
        closeTo(initialHeight, 1.0));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('rapid wallet selection persists last tap and keeps card visible',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    for (final entry in [
      ('w1', 'usd', 0),
      ('w2', 'eur', 1),
      ('w3', 'try', 2),
    ]) {
      await db.into(db.wallets).insert(WalletsCompanion.insert(
            walletPk: Value(entry.$1),
            name: entry.$1,
            order: entry.$3,
            currency: Value(entry.$2),
            decimals: const Value(2),
            homePageWidgetDisplay: const Value(
                [HomePageWidgetDisplay.WalletSwitcher]),
          ));
    }
    final wallets = await db.getAllWallets();
    final allWallets = _allWallets(wallets);
    appStateSettings['selectedWalletPk'] = 'w1';

    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('en')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => StreamProvider<AllWallets>.value(
          value: Stream<AllWallets>.value(allWallets),
          initialData: allWallets,
          child: WatchSelectedWalletPk(
            child: MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
              ),
              home: Scaffold(
                body: SizedBox(width: 300, child: HomePageWalletSwitcher()),
              ),
            ),
          ),
        ),
      ),
    ));
    await _settle(tester);
    await _settle(tester);
    expect(
      find.byWidgetPredicate((widget) =>
          widget is WalletEntry &&
          widget.walletWithDetails.wallet.walletPk == 'w1'),
      findsOneWidget,
    );
    final initialHeight =
        tester.getSize(find.byType(HomePageWalletSwitcher)).height;

    await tester.runAsync(() async {
      final first = setPrimaryWallet('w2', allWallets: allWallets);
      final second = setPrimaryWallet('w3', allWallets: allWallets);
      await Future.wait([first, second]);
    });
    await _settle(tester);
    await _settle(tester);

    expect(appStateSettings['selectedWalletPk'], 'w3');
    final stored =
        jsonDecode(sharedPreferences.getString('userSettings')!) as Map;
    expect(stored['selectedWalletPk'], 'w3');
    final w3 = tester.widget<WalletEntry>(find.byWidgetPredicate((widget) =>
        widget is WalletEntry &&
        widget.walletWithDetails.wallet.walletPk == 'w3'));
    expect(w3.selected, isTrue);
    expect(tester.getSize(find.byType(HomePageWalletSwitcher)).height,
        initialHeight);

    final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
    final selectedRect = tester.getRect(find.byWidgetPredicate((widget) =>
        widget is WalletEntry &&
        widget.walletWithDetails.wallet.walletPk == 'w3'));
    expect(selectedRect.left, greaterThanOrEqualTo(viewport.left - 0.5));
    expect(selectedRect.right, lessThanOrEqualTo(viewport.right + 0.5));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('exchange rate refresh reloads changed rates but not equal ones',
      (tester) async {
    appStateSettings['selectedWalletPk'] = 'wallet-try';
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 1.1,
      'try': 50,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-28';
    final wallets = [
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-try', 'try', order: 1),
    ];
    final allWallets = _allWallets(wallets);
    int factoryCalls = 0;
    final controllers = <StreamController<TotalWithCount?>>[];
    Stream<TotalWithCount?> factory(CurrencyConversionSnapshot snapshot) {
      factoryCalls++;
      final controller = StreamController<TotalWithCount?>();
      controllers.add(controller);
      controller.add(TotalWithCount(
        total: 10 * snapshot.amountRatioForCurrency('usd'),
        count: 1,
      ));
      return controller.stream;
    }

    await tester.pumpWidget(_localizedApp(
      wallets: allWallets,
      home: Scaffold(
        body: SizedBox(
          width: 240,
          child: TransactionsAmountBox(
            label: 'Net',
            streamKey: 'net',
            streamFactory: factory,
            textColor: Colors.black,
          ),
        ),
      ),
    ));
    await _settle(tester);
    expect(factoryCalls, 1);
    expect(find.text('₺500'), findsOneWidget);

    Future<void> fetch(Map<String, num> rates, String date) async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'date': date, 'usd': rates}),
          200,
        );
      });
      await tester.runAsync(() async {
        expect(
          await getExchangeRates(
            client: client,
            timeout: const Duration(seconds: 1),
          ),
          isTrue,
        );
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
    await fetch({'usd': 1, 'eur': 1.1, 'try': 50}, '2026-12-28');
    expect(factoryCalls, 1);
    expect(find.text('₺500'), findsOneWidget);
    await fetch({'usd': 1, 'eur': 1.1, 'try': 50}, '2026-12-29');
    expect(factoryCalls, 1);
    expect(find.text('₺500'), findsOneWidget);
    await fetch({'usd': 1, 'eur': 1.1, 'try': 60}, '2026-12-30');
    await _settle(tester);
    expect(factoryCalls, 2);
    expect(find.text('₺600'), findsOneWidget);

    controllers.first.add(TotalWithCount(total: 999, count: 9));
    await tester.pump();
    expect(find.text('₺600'), findsOneWidget);

    await fetch({'usd': 1, 'eur': 1.1, 'try': 60}, '2026-12-30');
    expect(factoryCalls, 2);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
