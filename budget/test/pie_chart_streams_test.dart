import 'dart:async';
import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/homePage/homePagePieChart.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/categoryEntry.dart';
import 'package:budget/widgets/pieChart.dart';
import 'package:budget/widgets/periodCyclePicker.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _CountingFinanceDatabase extends FinanceDatabase {
  _CountingFinanceDatabase() : super(NativeDatabase.memory());

  int getAllPinnedWalletsCalls = 0;
  int watchCategoryCalls = 0;
  List<String>? lastWalletPks;
  bool? lastIsIncome;
  String? lastSearchQuery;
  DateTimeRange? lastForcedDateTimeRange;

  @override
  (Stream<List<TransactionWallet>>, Future<List<TransactionWallet>>)
      getAllPinnedWallets(HomePageWidgetDisplay homePageWidgetDisplay) {
    getAllPinnedWalletsCalls++;
    return super.getAllPinnedWallets(homePageWidgetDisplay);
  }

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
    watchCategoryCalls++;
    lastWalletPks = walletPks == null ? null : List<String>.of(walletPks);
    lastIsIncome = isIncome;
    lastSearchQuery = searchFilters?.searchQuery;
    lastForcedDateTimeRange = forcedDateTimeRange;
    return super.watchTotalSpentInEachCategoryInTimeRangeFromCategories(
      allWallets: allWallets,
      start: start,
      end: end,
      categoryFks: categoryFks,
      categoryFksExclude: categoryFksExclude,
      budgetTransactionFilters: budgetTransactionFilters,
      memberTransactionFilters: memberTransactionFilters,
      member: member,
      onlyShowTransactionsBelongingToBudgetPk:
          onlyShowTransactionsBelongingToBudgetPk,
      budget: budget,
      allTime: allTime,
      walletPks: walletPks,
      isIncome: isIncome,
      followCustomPeriodCycle: followCustomPeriodCycle,
      mainCategoryPkIfSubCategories: mainCategoryPkIfSubCategories,
      includeAllSubCategories: includeAllSubCategories,
      countUnassignedTransactions: countUnassignedTransactions,
      cycleSettingsExtension: cycleSettingsExtension,
      searchFilters: searchFilters,
      forcedDateTimeRange: forcedDateTimeRange,
      paidOnly: paidOnly,
    );
  }
}

Future<_CountingFinanceDatabase> _createTestDatabase() async {
  final db = _CountingFinanceDatabase();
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
          categoryPk: const Value('cat-1'),
          name: 'Food',
          colour: const Value('4CAF50'),
          iconName: const Value('category.png'),
          emojiIconName: const Value('🍔'),
          order: 0,
        ),
      );
  await db.into(db.transactions).insert(
        TransactionsCompanion.insert(
          name: 'coffee',
          amount: -120,
          note: '',
          categoryFk: 'cat-1',
          walletFk: const Value('wallet-1'),
          dateCreated: Value(DateTime.now()),
          paid: const Value(true),
          income: const Value(false),
        ),
      );
  return db;
}

AllWallets _walletsFor(List<TransactionWallet> wallets) {
  return AllWallets(
    list: wallets,
    indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
  );
}

class _WalletPieHost extends StatefulWidget {
  const _WalletPieHost({
    required this.initialWallets,
    required this.walletsStream,
    this.initialFilters,
  });

  final AllWallets initialWallets;
  final Stream<AllWallets> walletsStream;
  final SearchFilters? initialFilters;

  @override
  State<_WalletPieHost> createState() => _WalletPieHostState();
}

class _WalletPieHostState extends State<_WalletPieHost> {
  SearchFilters? filters;
  DateTimeRange? selectedRange;
  List<String>? walletPks;
  TransactionCategory? selectedCategory;
  bool isIncome = false;
  int parentRebuilds = 0;
  final List<String?> selectedCategoryCallbacks = [];

  @override
  void initState() {
    super.initState();
    filters = widget.initialFilters;
  }

  void rebuild() {
    setState(() {
      parentRebuilds++;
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
                child: Column(
                  children: [
                    Text(selectedCategory?.categoryPk ?? 'none'),
                    Text('income:$isIncome'),
                    WalletCategoryPieChart(
                      walletPks: walletPks,
                      onSelectedCategory: (category) {
                        selectedCategoryCallbacks.add(category?.categoryPk);
                        setState(() {
                          selectedCategory = category;
                        });
                      },
                      onSelectedIncome: (income) {
                        setState(() {
                          isIncome = income;
                        });
                      },
                      cycleSettingsExtension: "",
                      isAllSpending: true,
                      searchFilters: filters,
                      selectedDateTimeRange: selectedRange,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomePieHost extends StatefulWidget {
  const _HomePieHost({
    required this.initialWallets,
    required this.walletsStream,
  });

  final AllWallets initialWallets;
  final Stream<AllWallets> walletsStream;

  @override
  State<_HomePieHost> createState() => _HomePieHostState();
}

class _HomePieHostState extends State<_HomePieHost> {
  int parentRebuilds = 0;

  void rebuild() {
    setState(() {
      parentRebuilds++;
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
            home: const Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 900,
                  child: HomePagePieChart(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

PieTouchResponse _responseFor(int index) {
  return PieTouchResponse(
    PieTouchedSection(PieChartSectionData(), index, 0, 0),
  );
}

BaseTouchCallback<PieTouchResponse> _touchCallback(WidgetTester tester) {
  final PieChart chart = tester.widget<PieChart>(find.byType(PieChart).first);
  return chart.data.pieTouchData.touchCallback!;
}

Future<void> _settlePie(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
}

class _PieDisplayTestHost extends StatefulWidget {
  const _PieDisplayTestHost({
    required this.data,
    required this.onSelected,
  });

  final List<CategoryWithTotal> data;
  final void Function(String, TransactionCategory?) onSelected;

  @override
  State<_PieDisplayTestHost> createState() => _PieDisplayTestHostState();
}

class _PieDisplayTestHostState extends State<_PieDisplayTestHost> {
  ThemeData theme = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
  );
  Locale? locale;
  int rebuilds = 0;

  void rebuild() {
    setState(() {
      rebuilds++;
    });
  }

  void setTheme(ThemeData value) {
    setState(() {
      theme = value;
    });
  }

  void setLocale(Locale value) {
    setState(() {
      locale = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('tr')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) {
          final Locale effectiveLocale = locale ?? context.locale;
          return MaterialApp(
            locale: effectiveLocale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            theme: theme,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: PieChartDisplay(
                    data: widget.data,
                    totalSpent: 100,
                    setSelectedCategory: widget.onSelected,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

List<CategoryWithTotal> _makeCategoriesForDisplay() {
  TransactionCategory makeCategory(String pk, String colour, String emoji) {
    return TransactionCategory(
      categoryPk: pk,
      name: pk,
      colour: colour,
      iconName: 'category.png',
      emojiIconName: emoji,
      dateCreated: DateTime(2024),
      order: 0,
      income: false,
    );
  }

  return [
    CategoryWithTotal(
      category: makeCategory('cat0', '4CAF50', '🍔'),
      total: 60,
    ),
    CategoryWithTotal(
      category: makeCategory('cat1', 'F44336', '🚗'),
      total: 40,
    ),
  ];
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
    appStateSettings['previewDemo'] = true;
    appStateSettings['customNumberFormat'] = true;
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 2};
    appStateSettings['selectedPeriodCycleType'] = CycleType.allTime.index;
    appStateSettings['selectedPeriodCycleTypePieChart'] =
        CycleType.allTime.index;
  });

  group('WalletCategoryPieChart stream and selection caching', () {
    Future<
        (
          _CountingFinanceDatabase,
          _WalletPieHostState,
          StreamController<AllWallets>
        )> pumpWalletPie(
      WidgetTester tester, {
      SearchFilters? initialFilters,
    }) async {
      tester.view.physicalSize = const Size(500, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _CountingFinanceDatabase db;
      late List<TransactionWallet> wallets;
      await tester.runAsync(() async {
        db = await _createTestDatabase();
        database = db;
        wallets = await db.getAllWallets();
      });
      final walletsController = StreamController<AllWallets>.broadcast();

      await tester.pumpWidget(
        _WalletPieHost(
          initialWallets: _walletsFor(wallets),
          walletsStream: walletsController.stream,
          initialFilters: initialFilters,
        ),
      );
      await _settlePie(tester);
      final host =
          tester.state<_WalletPieHostState>(find.byType(_WalletPieHost));
      return (db, host, walletsController);
    }

    testWidgets('unrelated parent rebuild keeps streams and chart data stable',
        (tester) async {
      final (db, host, _) = await pumpWalletPie(tester);
      expect(db.watchCategoryCalls, 1);
      final PieChartData beforeData =
          tester.widget<PieChart>(find.byType(PieChart).first).data;
      expect(tester.binding.hasScheduledFrame, isFalse);

      host.rebuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(db.watchCategoryCalls, 1);
      final PieChartData afterData =
          tester.widget<PieChart>(find.byType(PieChart).first).data;
      expect(identical(beforeData, afterData), isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'parent rebuild must not restart the pie animation');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets(
        'selection updates details once and does not resubscribe or loop',
        (tester) async {
      final (db, host, _) = await pumpWalletPie(tester);
      expect(db.watchCategoryCalls, 1);
      expect(find.byType(CategoryEntry), findsOneWidget);

      final callback = _touchCallback(tester);
      callback(FlTapDownEvent(TapDownDetails()), _responseFor(0));
      await tester.pump();

      expect(host.selectedCategoryCallbacks, ['cat-1']);
      expect(find.text('cat-1'), findsOneWidget);
      expect(db.watchCategoryCalls, 1);
      await tester.pump(const Duration(milliseconds: 600));

      final PieChartData selectedData =
          tester.widget<PieChart>(find.byType(PieChart).first).data;
      host.rebuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(host.selectedCategoryCallbacks, ['cat-1'],
          reason: 'parent rebuild must not re-fire selection callbacks');
      expect(db.watchCategoryCalls, 1);
      expect(
        identical(
          selectedData,
          tester.widget<PieChart>(find.byType(PieChart).first).data,
        ),
        isTrue,
        reason: 'same selection after parent rebuild must keep cached data',
      );

      callback(FlTapDownEvent(TapDownDetails()), _responseFor(0));
      await tester.pump();
      expect(host.selectedCategoryCallbacks, ['cat-1', null]);
      expect(find.text('none'), findsOneWidget);
      expect(db.watchCategoryCalls, 1);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets(
        'filter, date, currency, settings, wallet and database changes reload',
        (tester) async {
      final filters = SearchFilters(searchQuery: 'coffee');
      final (db, host, walletsController) =
          await pumpWalletPie(tester, initialFilters: filters);
      expect(db.watchCategoryCalls, 1);
      expect(db.lastSearchQuery, 'coffee');
      expect(find.byType(PieChartDisplay), findsOneWidget);

      filters.searchQuery = 'no-such-transaction';
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 2);
      expect(db.lastSearchQuery, 'no-such-transaction');
      await _settlePie(tester);
      expect(find.byType(PieChartDisplay), findsNothing,
          reason: 'fresh stream data after the filter change must show');

      filters.searchQuery = 'coffee';
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 3);
      await _settlePie(tester);
      expect(find.byType(PieChartDisplay), findsOneWidget);

      host.selectedRange = DateTimeRange(
        start: DateTime(2020, 1, 1),
        end: DateTime(2020, 2, 1),
      );
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 4);
      expect(db.lastForcedDateTimeRange?.start, DateTime(2020, 1, 1));

      appStateSettings['customCurrencyAmounts'] = {'usd': 3};
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 5);

      appStateSettings['selectedPeriodCycleType'] = CycleType.pastDays.index;
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 6);

      host.walletPks = ['wallet-1'];
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 7);
      expect(db.lastWalletPks, ['wallet-1']);

      late AllWallets updatedWallets;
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
        updatedWallets = _walletsFor(await db.getAllWallets());
        walletsController.add(updatedWallets);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(db.watchCategoryCalls, 8);

      late _CountingFinanceDatabase replacementDb;
      await tester.runAsync(() async {
        replacementDb = await _createTestDatabase();
      });
      database = replacementDb;
      host.rebuild();
      await tester.pump();
      expect(db.watchCategoryCalls, 8);
      expect(replacementDb.watchCategoryCalls, 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });

  group('HomePagePieChart stream and selection caching', () {
    Future<(_CountingFinanceDatabase, _HomePieHostState)> pumpHomePie(
        WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _CountingFinanceDatabase db;
      late List<TransactionWallet> wallets;
      await tester.runAsync(() async {
        db = await _createTestDatabase();
        database = db;
        wallets = await db.getAllWallets();
      });
      final walletsController = StreamController<AllWallets>.broadcast();

      await tester.pumpWidget(
        _HomePieHost(
          initialWallets: _walletsFor(wallets),
          walletsStream: walletsController.stream,
        ),
      );
      await _settlePie(tester);
      return (
        db,
        tester.state<_HomePieHostState>(find.byType(_HomePieHost)),
      );
    }

    testWidgets(
        'parent rebuild keeps pinned and category watchers and chart data',
        (tester) async {
      final (db, host) = await pumpHomePie(tester);
      expect(db.getAllPinnedWalletsCalls, 2);
      expect(db.watchCategoryCalls, 2);
      final PieChartData beforeData =
          tester.widget<PieChart>(find.byType(PieChart).first).data;
      expect(find.byType(CategoryEntry), findsNothing);

      host.rebuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(db.getAllPinnedWalletsCalls, 2);
      expect(db.watchCategoryCalls, 2);
      expect(
        identical(
          beforeData,
          tester.widget<PieChart>(find.byType(PieChart).first).data,
        ),
        isTrue,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('pie selection shows details without resubscribing',
        (tester) async {
      final (db, _) = await pumpHomePie(tester);
      expect(db.watchCategoryCalls, 2);
      expect(find.byType(CategoryEntry), findsNothing);

      final callback = _touchCallback(tester);
      callback(FlTapDownEvent(TapDownDetails()), _responseFor(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(db.watchCategoryCalls, 2);
      expect(find.byType(CategoryEntry), findsOneWidget);
      final PieChartData selectedData =
          tester.widget<PieChart>(find.byType(PieChart).first).data;

      final Tappable outerTappable = tester.widget<Tappable>(
        find
            .descendant(
              of: find.byType(HomePagePieChart),
              matching: find.byType(Tappable),
            )
            .first,
      );
      outerTappable.onTap!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(db.watchCategoryCalls, 2);
      expect(find.byType(CategoryEntry), findsNothing);
      expect(
        identical(
          selectedData,
          tester.widget<PieChart>(find.byType(PieChart).first).data,
        ),
        isFalse,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });

  group('PieChartDisplay cache invalidation', () {
    testWidgets('theme and locale changes regenerate colors and data',
        (tester) async {
      final data = _makeCategoriesForDisplay();
      await tester.pumpWidget(
        _PieDisplayTestHost(data: data, onSelected: (_, __) {}),
      );
      await tester.pump();
      final PieChartData initialData =
          tester.widget<PieChart>(find.byType(PieChart)).data;
      final Color initialColor = initialData.sections.first.color;

      final host = tester
          .state<_PieDisplayTestHostState>(find.byType(_PieDisplayTestHost));
      host.rebuild();
      await tester.pump();
      expect(
        identical(
          initialData,
          tester.widget<PieChart>(find.byType(PieChart)).data,
        ),
        isTrue,
        reason: 'unrelated rebuild must reuse cached chart data',
      );

      host.setTheme(
        ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.red,
            brightness: Brightness.dark,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final PieChartData themedData =
          tester.widget<PieChart>(find.byType(PieChart)).data;
      expect(identical(initialData, themedData), isFalse);
      expect(themedData.sections.first.color, isNot(initialColor));

      host.setLocale(const Locale('tr'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final PieChartData localedData =
          tester.widget<PieChart>(find.byType(PieChart)).data;
      expect(identical(themedData, localedData), isFalse);

      appStateSettings['percentagePrecision'] = 1;
      host.rebuild();
      await tester.pump();
      expect(find.textContaining('60.0%'), findsOneWidget);

      appStateSettings['customNumberFormat'] = true;
      appStateSettings['numberFormatDecimal'] = ',';
      appStateSettings['percentagePrecision'] = 2;
      host.rebuild();
      await tester.pump();
      expect(find.textContaining('60,00%'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });
}
