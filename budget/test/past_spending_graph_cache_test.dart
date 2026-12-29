import 'dart:async';
import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/homePage/homePageLineGraph.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/lineGraph.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _SpyFinanceDatabase extends FinanceDatabase {
  _SpyFinanceDatabase() : super(NativeDatabase.memory());

  int totalBeforeCalls = 0;
  int transactionsCalls = 0;
  int earliestLatestCalls = 0;
  final List<SearchFilters?> searchFilterArgs = [];
  final List<Map<String, dynamic>?> settingsArgs = [];

  @override
  Stream<double?> getTotalBeforeStartDateInTimeRangeFromCategories(
    DateTime start,
    List<String> categoryFks,
    bool allCategories,
    bool isPaidOnly,
    bool? isIncome,
    List<BudgetTransactionFilters>? budgetTransactionFilters,
    List<String>? memberTransactionFilters, {
    String? member,
    String? onlyShowTransactionsBelongingToBudgetPk,
    Budget? budget,
    List<String>? walletPks,
    required AllWallets allWallets,
    bool followCustomPeriodCycle = false,
    String cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
    Map<String, dynamic>? appStateSettingsPassed,
  }) {
    totalBeforeCalls++;
    searchFilterArgs.add(searchFilters);
    settingsArgs.add(appStateSettingsPassed);
    return super.getTotalBeforeStartDateInTimeRangeFromCategories(
      start,
      categoryFks,
      allCategories,
      isPaidOnly,
      isIncome,
      budgetTransactionFilters,
      memberTransactionFilters,
      member: member,
      onlyShowTransactionsBelongingToBudgetPk:
          onlyShowTransactionsBelongingToBudgetPk,
      budget: budget,
      walletPks: walletPks,
      allWallets: allWallets,
      followCustomPeriodCycle: followCustomPeriodCycle,
      cycleSettingsExtension: cycleSettingsExtension,
      searchFilters: searchFilters,
      forcedDateTimeRange: forcedDateTimeRange,
      appStateSettingsPassed: appStateSettingsPassed,
    );
  }

  @override
  Stream<List<Transaction>> getTransactionsInTimeRangeFromCategories(
    DateTime start,
    DateTime end,
    List<String>? categoryFks,
    List<String>? categoryFksExclude,
    bool isPaidOnly,
    bool? isIncome,
    List<BudgetTransactionFilters>? budgetTransactionFilters,
    List<String>? memberTransactionFilters, {
    String? member,
    String? onlyShowTransactionsBelongingToBudgetPk,
    Budget? budget,
    List<String>? walletPks,
    bool followCustomPeriodCycle = false,
    String cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
  }) {
    transactionsCalls++;
    return super.getTransactionsInTimeRangeFromCategories(
      start,
      end,
      categoryFks,
      categoryFksExclude,
      isPaidOnly,
      isIncome,
      budgetTransactionFilters,
      memberTransactionFilters,
      member: member,
      onlyShowTransactionsBelongingToBudgetPk:
          onlyShowTransactionsBelongingToBudgetPk,
      budget: budget,
      walletPks: walletPks,
      followCustomPeriodCycle: followCustomPeriodCycle,
      cycleSettingsExtension: cycleSettingsExtension,
      searchFilters: searchFilters,
      forcedDateTimeRange: forcedDateTimeRange,
    );
  }

  @override
  Stream<EarliestLatestDateTime?> watchEarliestLatestTransactionDateTime({
    required SearchFilters? searchFilters,
    bool? paid = true,
  }) {
    earliestLatestCalls++;
    return super.watchEarliestLatestTransactionDateTime(
      searchFilters: searchFilters,
      paid: paid,
    );
  }
}

class _PastGraphHost extends StatefulWidget {
  const _PastGraphHost({
    required this.initialWallets,
    required this.walletsStream,
    this.initialFilters,
    this.initialStart,
    this.initialEnd,
    this.allTime = false,
  });

  final AllWallets initialWallets;
  final Stream<AllWallets> walletsStream;
  final SearchFilters? initialFilters;
  final DateTime? initialStart;
  final DateTime? initialEnd;
  final bool allTime;

  @override
  State<_PastGraphHost> createState() => _PastGraphHostState();
}

class _PastGraphHostState extends State<_PastGraphHost> {
  SearchFilters? filters;
  late DateTime? start;
  late DateTime? end;
  int rebuildCount = 0;

  @override
  void initState() {
    super.initState();
    filters = widget.initialFilters;
    start = widget.initialStart;
    end = widget.initialEnd;
  }

  void rebuild() {
    setState(() {
      rebuildCount++;
    });
  }

  @override
  Widget build(BuildContext context) {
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
          value: widget.walletsStream,
          initialData: widget.initialWallets,
          child: MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PastSpendingGraph(
                    isIncome: null,
                    searchFilters: filters,
                    customStartDate: start,
                    customEndDate: end,
                    allTimeUpToFirstTransaction: widget.allTime,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<_SpyFinanceDatabase> _createDatabase() async {
  final db = _SpyFinanceDatabase();
  await db.into(db.wallets).insert(
        WalletsCompanion.insert(
          walletPk: const Value('wallet-1'),
          name: 'Cash',
          order: 0,
          currency: const Value('usd'),
          decimals: const Value(0),
        ),
      );
  await db.into(db.categories).insert(
        CategoriesCompanion.insert(
          categoryPk: const Value('category-1'),
          name: 'Food',
          order: 0,
        ),
      );
  await db.into(db.transactions).insert(
        TransactionsCompanion.insert(
          name: 'Lunch',
          amount: -100,
          note: '',
          categoryFk: 'category-1',
          walletFk: const Value('wallet-1'),
          dateCreated: Value(DateTime(2024, 1, 15, 12)),
          paid: const Value(true),
          income: const Value(false),
        ),
      );
  return db;
}

AllWallets _walletsFor(List<TransactionWallet> wallets) {
  return AllWallets(
    list: wallets,
    indexedByPk: {
      for (final wallet in wallets) wallet.walletPk: wallet,
    },
  );
}

Future<void> _pumpUntilSettled(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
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
    defaultSettings = await getDefaultPreferences();
  });

  setUp(() async {
    appStateSettings = jsonDecode(jsonEncode(defaultSettings));
    appStateSettings['selectedWalletPk'] = 'wallet-1';
    appStateSettings['customNumberFormat'] = true;
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 2};
    appStateSettings['customCurrencyAmounts'] = {};
    appStateSettings['showCumulativeSpending'] = true;
    appStateSettings['ignorePastAmountSpent'] = false;
  });

  Future<
      (
        _SpyFinanceDatabase,
        _PastGraphHostState,
        StreamController<AllWallets>,
      )> pumpGraph(
    WidgetTester tester, {
    SearchFilters? initialFilters,
    DateTime? initialStart,
    DateTime? initialEnd,
    bool allTime = false,
  }) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late _SpyFinanceDatabase db;
    late List<TransactionWallet> wallets;
    await tester.runAsync(() async {
      db = await _createDatabase();
      database = db;
      wallets = await db.getAllWallets();
    });
    final allWallets = _walletsFor(wallets);
    final walletsController = StreamController<AllWallets>.broadcast();
    addTearDown(walletsController.close);

    await tester.pumpWidget(
      _PastGraphHost(
        initialWallets: allWallets,
        walletsStream: walletsController.stream,
        initialFilters: initialFilters,
        initialStart: initialStart ?? DateTime(2024, 1, 1),
        initialEnd: initialEnd ?? DateTime(2024, 1, 31),
        allTime: allTime,
      ),
    );
    await _pumpUntilSettled(tester);
    await _pumpUntilSettled(tester);

    final host = tester.state<_PastGraphHostState>(find.byType(_PastGraphHost));
    return (db, host, walletsController);
  }

  group('PastSpendingGraph caching', () {
    testWidgets('unrelated parent rebuild keeps streams and Future',
        (tester) async {
      final filters = SearchFilters(
        positiveCashFlow: true,
        subcategoryPks: null,
        searchQuery: 'lunch',
      );
      final (db, host, _) = await pumpGraph(
        tester,
        initialFilters: filters,
      );

      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);
      expect(find.byType(LineChart), findsOneWidget);

      final totalStream = tester
          .widget<StreamBuilder<double?>>(
            find.byType(StreamBuilder<double?>),
          )
          .stream;
      final transactionsStream = tester
          .widget<StreamBuilder<List<Transaction>>>(
            find.byType(StreamBuilder<List<Transaction>>),
          )
          .stream;
      final pointsFuture = tester
          .widget<FutureBuilder<List<Pair>>>(
            find.byType(FutureBuilder<List<Pair>>),
          )
          .future;

      host.rebuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);
      expect(
        identical(
          tester
              .widget<StreamBuilder<double?>>(
                find.byType(StreamBuilder<double?>),
              )
              .stream,
          totalStream,
        ),
        isTrue,
      );
      expect(
        identical(
          tester
              .widget<StreamBuilder<List<Transaction>>>(
                find.byType(StreamBuilder<List<Transaction>>),
              )
              .stream,
          transactionsStream,
        ),
        isTrue,
      );
      expect(
        identical(
          tester
              .widget<FutureBuilder<List<Pair>>>(
                find.byType(FutureBuilder<List<Pair>>),
              )
              .future,
          pointsFuture,
        ),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets(
        'mutable filters and date changes reload once; same-day time is normalized',
        (tester) async {
      final filters = SearchFilters(
        positiveCashFlow: true,
        subcategoryPks: null,
      );
      final (db, host, _) = await pumpGraph(
        tester,
        initialFilters: filters,
      );
      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);

      // Same calendar day with a different time is semantically unchanged.
      host.start = DateTime(2024, 1, 1, 17, 30);
      host.end = DateTime(2024, 1, 31, 23, 59);
      host.rebuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);

      // In-place filter mutation must be detected through the stored snapshot.
      filters.searchQuery = 'mutated in place';
      host.rebuild();
      await _pumpUntilSettled(tester);
      expect(db.totalBeforeCalls, 2);
      expect(db.transactionsCalls, 2);
      expect(db.searchFilterArgs.last?.searchQuery, 'mutated in place');

      // Null vs empty subcategory means different selections.
      filters.subcategoryPks = [];
      host.rebuild();
      await _pumpUntilSettled(tester);
      expect(db.totalBeforeCalls, 3);
      expect(db.transactionsCalls, 3);

      // Different date range.
      host.start = DateTime(2024, 1, 2);
      host.rebuild();
      await _pumpUntilSettled(tester);
      expect(db.totalBeforeCalls, 4);
      expect(db.transactionsCalls, 4);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('wallet and currency rate changes reload streams',
        (tester) async {
      final (db, host, walletsController) = await pumpGraph(tester);
      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);

      appStateSettings['customCurrencyAmounts'] = {'usd': 3};
      host.rebuild();
      await _pumpUntilSettled(tester);
      expect(db.totalBeforeCalls, 2);
      expect(db.transactionsCalls, 2);

      await tester.runAsync(() async {
        await db.into(db.wallets).insert(
              WalletsCompanion.insert(
                walletPk: const Value('wallet-2'),
                name: 'Bank',
                order: 1,
                currency: const Value('eur'),
                decimals: const Value(0),
              ),
            );
        final wallets = await db.getAllWallets();
        walletsController.add(_walletsFor(wallets));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await _pumpUntilSettled(tester);
      expect(db.totalBeforeCalls, 3);
      expect(db.transactionsCalls, 3);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('fresh transaction emissions update points without new streams',
        (tester) async {
      final (db, _, _) = await pumpGraph(tester);
      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);
      expect(find.byType(LineChart), findsOneWidget);

      final transactionsStream = tester
          .widget<StreamBuilder<List<Transaction>>>(
            find.byType(StreamBuilder<List<Transaction>>),
          )
          .stream;
      final pointsBefore = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineBarsData
          .first
          .spots
          .map((spot) => spot.y)
          .toList();

      await tester.runAsync(() async {
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                name: 'Dinner',
                amount: -250,
                note: '',
                categoryFk: 'category-1',
                walletFk: const Value('wallet-1'),
                dateCreated: Value(DateTime(2024, 1, 20, 18)),
                paid: const Value(true),
                income: const Value(false),
              ),
            );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await _pumpUntilSettled(tester);

      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);
      expect(
        identical(
          tester
              .widget<StreamBuilder<List<Transaction>>>(
                find.byType(StreamBuilder<List<Transaction>>),
              )
              .stream,
          transactionsStream,
        ),
        isTrue,
      );
      final pointsAfter = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineBarsData
          .first
          .spots
          .map((spot) => spot.y)
          .toList();
      expect(pointsAfter, isNot(equals(pointsBefore)));
      expect(pointsAfter.any((y) => y <= -350), isTrue,
          reason: 'fresh cumulative points should include both expenses');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('all-time earliest stream and graph streams stay cached',
        (tester) async {
      final filters = SearchFilters(subcategoryPks: null);
      final (db, host, _) = await pumpGraph(
        tester,
        initialFilters: filters,
        allTime: true,
      );
      expect(db.earliestLatestCalls, 1);
      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);

      host.rebuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.earliestLatestCalls, 1);
      expect(db.totalBeforeCalls, 1);
      expect(db.transactionsCalls, 1);

      host.filters = SearchFilters(
        subcategoryPks: null,
        searchQuery: 'lunch',
      );
      host.rebuild();
      await _pumpUntilSettled(tester);
      expect(db.earliestLatestCalls, 2);
      expect(db.totalBeforeCalls, 2);
      expect(db.transactionsCalls, 2);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });

  group('calculatePoints parity', () {
    Transaction tx(int index, DateTime date) {
      return Transaction(
        transactionPk: 'tx-$index',
        name: 'tx-$index',
        amount: index.isEven ? -10.0 : 25.5,
        note: '',
        categoryFk: 'category-1',
        walletFk: 'wallet-1',
        dateCreated: date,
        income: index.isOdd,
        paid: index % 7 != 0,
        skipPaid: false,
      );
    }

    void expectPairsEqual(List<Pair> actual, List<Pair> expected) {
      expect(actual.length, expected.length);
      for (int i = 0; i < expected.length; i++) {
        expect(actual[i].x, expected[i].x, reason: 'x at $i');
        expect(actual[i].y, expected[i].y, reason: 'y at $i');
        expect(actual[i].dateTime, expected[i].dateTime, reason: 'date at $i');
      }
    }

    test('small lists use the synchronous path and match direct results',
        () async {
      final wallets = AllWallets(list: const [], indexedByPk: const {});
      final params = CalculatePointsParams(
        transactions: [
          for (int i = 0; i < 30; i++) tx(i, DateTime(2024, 1, 1 + i % 28, 9)),
        ],
        customStartDate: DateTime(2024, 1, 1),
        customEndDate: DateTime(2024, 1, 31),
        totalSpentBefore: 42,
        isIncome: null,
        allWallets: wallets,
        showCumulativeSpending: true,
        appStateSettingsPassed: {
          'selectedWalletPk': 'wallet-1',
          'customCurrencyAmounts': <String, dynamic>{},
          'cachedCurrencyExchange': <String, dynamic>{},
        },
      );
      final expected = calculatePoints(params);
      final syncResult =
          await calculatePointsForDisplay(params, allowSync: true);
      expectPairsEqual(syncResult, expected);
    });

    test('isolated path matches sync points for large and all-time requests',
        () async {
      final wallet = TransactionWallet(
        walletPk: 'wallet-1',
        name: 'Cash',
        order: 0,
        currency: 'usd',
        decimals: 2,
        dateCreated: DateTime(2024),
      );
      final wallets = AllWallets(
        list: [wallet],
        indexedByPk: {'wallet-1': wallet},
      );
      final settings = {
        'selectedWalletPk': 'wallet-1',
        'customCurrencyAmounts': <String, dynamic>{},
        'cachedCurrencyExchange': <String, dynamic>{},
      };
      final smallParams = CalculatePointsParams(
        transactions: [
          for (int i = 0; i < 10; i++) tx(i, DateTime(2024, 1, 1 + i)),
        ],
        customStartDate: DateTime(2024, 1, 1),
        customEndDate: DateTime(2024, 1, 31),
        totalSpentBefore: 0,
        isIncome: null,
        allWallets: wallets,
        showCumulativeSpending: true,
        appStateSettingsPassed: settings,
      );
      final allTimeIsolated = await calculatePointsForDisplay(
        smallParams,
        allowSync: false,
      );
      expectPairsEqual(allTimeIsolated, calculatePoints(smallParams));

      final largeParams = CalculatePointsParams(
        transactions: [
          for (int i = 0; i < 501; i++)
            tx(i, DateTime(2024, 1, 1 + i % 31, 12)),
        ],
        customStartDate: DateTime(2024, 1, 1),
        customEndDate: DateTime(2024, 1, 31),
        totalSpentBefore: 17,
        isIncome: null,
        allWallets: wallets,
        showCumulativeSpending: false,
        appStateSettingsPassed: settings,
      );
      final genericIsolated = await calculatePointsForDisplay(
        largeParams,
        allowSync: true,
      );
      expectPairsEqual(genericIsolated, calculatePoints(largeParams));
    });
  });
}
