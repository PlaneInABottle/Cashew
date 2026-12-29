import 'dart:async';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/homePage/homePageLineGraph.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/transactionEntries.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _ControlledGraphDatabase extends FinanceDatabase {
  _ControlledGraphDatabase() : super(NativeDatabase.memory());

  int totalBeforeCalls = 0;
  int transactionsCalls = 0;
  int earliestLatestCalls = 0;
  final List<Map<String, dynamic>?> settingsArgs = [];
  final List<StreamController<double?>> totalControllers = [];
  final List<StreamController<List<Transaction>>> transactionControllers = [];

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
    settingsArgs.add(appStateSettingsPassed);
    final controller = StreamController<double?>();
    totalControllers.add(controller);
    return controller.stream;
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
    final controller = StreamController<List<Transaction>>();
    transactionControllers.add(controller);
    return controller.stream;
  }

  @override
  Stream<EarliestLatestDateTime?> watchEarliestLatestTransactionDateTime({
    required SearchFilters? searchFilters,
    bool? paid = true,
  }) {
    earliestLatestCalls++;
    return StreamController<EarliestLatestDateTime?>().stream;
  }
}

class _ControlledEntriesDatabase extends FinanceDatabase {
  _ControlledEntriesDatabase() : super(NativeDatabase.memory());

  int listCalls = 0;
  int netCalls = 0;
  final List<StreamController<List<TransactionWithCategory>>> listControllers =
      [];

  @override
  Stream<List<TransactionWithCategory>> getTransactionCategoryWithDay(
    DateTime? start,
    DateTime? end, {
    String search = "",
    List<String>? categoryFks,
    List<String>? categoryFksExclude,
    List<String> walletFks = const [],
    required List<BudgetTransactionFilters>? budgetTransactionFilters,
    required List<String>? memberTransactionFilters,
    String? member,
    String? onlyShowTransactionsBelongingToBudgetPk,
    SearchFilters? searchFilters,
    int? limit,
    Budget? budget,
  }) {
    listCalls++;
    final controller = StreamController<List<TransactionWithCategory>>();
    listControllers.add(controller);
    return controller.stream;
  }

  @override
  Stream<double?> watchTotalNetBeforeStartDateTransactionCategoryWithDay({
    required AllWallets allWallets,
    DateTime? start,
    required DateTime? end,
    String search = "",
    List<String>? categoryFks,
    List<String>? categoryFksExclude,
    List<String> walletFks = const [],
    required List<BudgetTransactionFilters>? budgetTransactionFilters,
    required List<String>? memberTransactionFilters,
    String? member,
    String? onlyShowTransactionsBelongingToBudgetPk,
    SearchFilters? searchFilters,
    int? limit,
    Budget? budget,
  }) {
    netCalls++;
    return Stream<double?>.value(0);
  }
}

class _GraphHost extends StatefulWidget {
  const _GraphHost({
    required this.wallets,
    this.filters,
    this.allTime = false,
  });

  final AllWallets wallets;
  final SearchFilters? filters;
  final bool allTime;

  @override
  State<_GraphHost> createState() => _GraphHostState();
}

class _GraphHostState extends State<_GraphHost> {
  SearchFilters? filters;

  @override
  void initState() {
    super.initState();
    filters = widget.filters;
  }

  void rebuild() {
    setState(() {});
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
        builder: (context) => MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          ),
          home: Provider<AllWallets>.value(
            value: widget.wallets,
            child: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PastSpendingGraph(
                    isIncome: null,
                    searchFilters: filters,
                    customStartDate: DateTime(2024, 1, 1),
                    customEndDate: DateTime(2024, 1, 31),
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

class _EntriesHost extends StatefulWidget {
  const _EntriesHost({
    required this.wallets,
    required this.filters,
  });

  final AllWallets wallets;
  final SearchFilters filters;

  @override
  State<_EntriesHost> createState() => _EntriesHostState();
}

class _EntriesHostState extends State<_EntriesHost> {
  late SearchFilters filters;

  @override
  void initState() {
    super.initState();
    filters = widget.filters;
  }

  void setFilters(SearchFilters value) {
    setState(() {
      filters = value;
    });
  }

  void rebuild() {
    setState(() {});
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
        builder: (context) => MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          ),
          home: Provider<AllWallets>.value(
            value: widget.wallets,
            child: Scaffold(
              body: SingleChildScrollView(
                child: TransactionEntries(
                  DateTime(2024, 1, 1),
                  DateTime(2024, 1, 31),
                  renderType:
                      TransactionEntriesRenderType.implicitlyAnimatedNonSlivers,
                  showNoResults: false,
                  searchFilters: filters,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

TransactionWallet _wallet(String pk, String currency) {
  return TransactionWallet(
    walletPk: pk,
    name: pk,
    order: 0,
    currency: currency,
    decimals: 2,
    dateCreated: DateTime(2024),
  );
}

AllWallets _allWallets(List<TransactionWallet> wallets) {
  return AllWallets(
    list: wallets,
    indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
  );
}

Transaction _tx(String pk, double amount, DateTime date, String walletPk) {
  return Transaction(
    transactionPk: pk,
    name: pk,
    amount: amount,
    note: '',
    categoryFk: 'cat-1',
    walletFk: walletPk,
    dateCreated: date,
    income: amount > 0,
    paid: true,
    skipPaid: false,
  );
}

TransactionWithCategory _row(Transaction transaction) {
  return TransactionWithCategory(
    category: TransactionCategory(
      categoryPk: 'cat-1',
      name: 'Food',
      dateCreated: DateTime(2024),
      order: 0,
      income: false,
    ),
    transaction: transaction,
    objectiveLoan: null,
  );
}

List<double> _chartY(WidgetTester tester) {
  return tester
      .widget<LineChart>(find.byType(LineChart))
      .data
      .lineBarsData
      .first
      .spots
      .map((spot) => spot.y)
      .toList();
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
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
    await loadLanguageNamesJSON();
    defaultSettings = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = Map<String, dynamic>.from(defaultSettings);
    appStateSettings['selectedWalletPk'] = 'wallet-usd';
    appStateSettings['customNumberFormat'] = true;
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 0.5};
    appStateSettings['customCurrencyAmounts'] = {};
    appStateSettings['showCumulativeSpending'] = true;
    appStateSettings['ignorePastAmountSpent'] = false;
    appStateSettings['batterySaver'] = false;
    appStateSettings['netSpendingDayTotal'] = false;
  });

  Future<_ControlledGraphDatabase> pumpGraph(
    WidgetTester tester, {
    List<TransactionWallet>? wallets,
    SearchFilters? filters,
    bool allTime = false,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = _ControlledGraphDatabase();
    database = db;
    addTearDown(() async {
      for (final controller in db.totalControllers) {
        await controller.close();
      }
      for (final controller in db.transactionControllers) {
        await controller.close();
      }
      await db.close();
    });
    final allWallets = _allWallets(wallets ??
        [
          _wallet('wallet-usd', 'usd'),
          _wallet('wallet-usd2', 'usd'),
          _wallet('wallet-eur', 'eur'),
        ]);
    await tester.pumpWidget(
      _GraphHost(
        wallets: allWallets,
        filters: filters,
        allTime: allTime,
      ),
    );
    await tester.pump();
    if (settle) {
      final List<Transaction> initialTransactions = [
        _tx('tx-1', -100, DateTime(2024, 1, 15, 12), 'wallet-usd'),
      ];
      if (db.totalControllers.isNotEmpty) {
        db.totalControllers.last.add(0);
      }
      if (db.transactionControllers.isNotEmpty) {
        db.transactionControllers.last.add(initialTransactions);
      }
      await _settle(tester);
    }
    return db;
  }

  testWidgets(
      'currency switch keeps geometry and curve, refreshes total query only, and does not replay reveal',
      (tester) async {
    final db = await pumpGraph(tester);
    expect(find.byType(LineChart), findsOneWidget);
    expect(db.totalBeforeCalls, 1);
    expect(db.transactionsCalls, 1);
    expect(find.byType(LineChart).evaluate().length, 1);
    final Size sizeBefore = tester.getSize(find.byType(LineChart));
    final LineChart chartBefore =
        tester.widget<LineChart>(find.byType(LineChart));
    final Key? keyBefore = chartBefore.key;
    expect(_chartY(tester).last, closeTo(-100, 0.001));
    expect(chartBefore.data.maxX, closeTo(30, 0.001));
    expect(db.settingsArgs.single?['selectedWalletPk'], 'wallet-usd');

    appStateSettings['selectedWalletPk'] = 'wallet-eur';
    final host = tester.state<_GraphHostState>(find.byType(_GraphHost));
    host.rebuild();
    await tester.pump();

    // Fixed geometry and no reveal replay while the new total is pending.
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.getSize(find.byType(LineChart)), sizeBefore);
    final LineChart chartAfterSwitch =
        tester.widget<LineChart>(find.byType(LineChart));
    expect(chartAfterSwitch.data.maxX, closeTo(30, 0.001),
        reason: 'the reveal must not restart on currency switch');
    expect(chartAfterSwitch.key, isNot(equals(keyBefore)),
        reason: 'cross-currency data must not tween from the old series');
    // Old currency curve was scaled by eur/usd = 0.5 with the new labels.
    expect(_chartY(tester).last, closeTo(-50, 0.001));
    expect(_chartY(tester).any((y) => (y + 100).abs() < 0.001), isFalse);

    // Transaction query is reused; total query is refreshed with captured settings.
    expect(db.totalBeforeCalls, 2);
    expect(db.transactionsCalls, 1);
    expect(db.settingsArgs.last?['selectedWalletPk'], 'wallet-eur');

    // Late completion from the superseded total is rejected.
    db.totalControllers.first.add(12345);
    await tester.pump();
    expect(_chartY(tester).last, closeTo(-50, 0.001));

    // Authoritative new total reconciles the curve.
    db.totalControllers.last.add(0);
    await _settle(tester);
    expect(_chartY(tester).last, closeTo(-50, 0.001));
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.getSize(find.byType(LineChart)), sizeBefore);
  });

  testWidgets('same-currency wallet switch reuses both graph queries',
      (tester) async {
    final db = await pumpGraph(tester);
    expect(db.totalBeforeCalls, 1);
    expect(db.transactionsCalls, 1);

    appStateSettings['selectedWalletPk'] = 'wallet-usd2';
    tester.state<_GraphHostState>(find.byType(_GraphHost)).rebuild();
    await tester.pump();

    expect(db.totalBeforeCalls, 1);
    expect(db.transactionsCalls, 1);
    expect(find.byType(LineChart), findsOneWidget);
    expect(_chartY(tester).last, closeTo(-100, 0.001));
  });

  testWidgets('total and transaction streams subscribe in parallel',
      (tester) async {
    final db = await pumpGraph(tester, settle: false);
    expect(db.totalBeforeCalls, 1);
    expect(db.transactionsCalls, 1);
    expect(db.totalControllers.single.hasListener, isTrue);
    expect(db.transactionControllers.single.hasListener, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('stale stream completions are rejected after selector change',
      (tester) async {
    final db = await pumpGraph(
      tester,
      filters: SearchFilters(positiveCashFlow: false),
    );
    expect(_chartY(tester).last, closeTo(-100, 0.001));
    expect(db.totalBeforeCalls, 1);
    expect(db.transactionsCalls, 1);

    final host = tester.state<_GraphHostState>(find.byType(_GraphHost));
    host.filters = SearchFilters(positiveCashFlow: true);
    host.rebuild();
    await tester.pump();
    expect(db.totalBeforeCalls, 2);
    expect(db.transactionsCalls, 2);

    // Old points are not shown under the new selector while loading, and no
    // placeholder series is mounted to tween into the real series later.
    expect(find.byType(LineChart), findsNothing,
        reason:
            'stale or placeholder series must not be mounted while loading');

    // Late results from the first generation are ignored.
    db.totalControllers.first.add(-999);
    db.transactionControllers.first
        .add([_tx('stale-tx', -999, DateTime(2024, 1, 20), 'wallet-usd')]);
    await tester.pump();
    expect(find.byType(LineChart), findsNothing);

    db.totalControllers.last.add(0);
    db.transactionControllers.last
        .add([_tx('fresh-tx', -25, DateTime(2024, 1, 20), 'wallet-usd')]);
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.byType(LineChart), findsOneWidget);
    expect(_chartY(tester).last, closeTo(-25, 0.001));
    expect(_chartY(tester).any((y) => y <= -100), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason:
            'the first real selector series must not tween from a placeholder');
    await _settle(tester);
    expect(_chartY(tester).last, closeTo(-25, 0.001));
  });

  testWidgets('reduced motion and empty data still render a settled graph',
      (tester) async {
    appStateSettings['batterySaver'] = true;
    final db = await pumpGraph(tester, settle: false);
    db.totalControllers.last.add(0);
    db.transactionControllers.last.add(const []);
    await _settle(tester);
    final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.duration, Duration.zero);
    expect(chart.curve, Curves.linear);
    expect(_chartY(tester).last, closeTo(0, 0.001));
    expect(find.byType(LineChart), findsOneWidget);
  });

  testWidgets(
      'transaction entries cache queries, hide stale selector rows, and invalidate currency-dependent filters',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = _ControlledEntriesDatabase();
    database = db;
    addTearDown(() async {
      for (final controller in db.listControllers) {
        await controller.close();
      }
      await db.close();
    });
    final allWallets = _allWallets([
      _wallet('wallet-usd', 'usd'),
      _wallet('wallet-eur', 'eur'),
    ]);
    final outgoing = _row(_tx('out', -5, DateTime(2024, 1, 10), 'wallet-usd'));
    final incoming = _row(_tx('in', 10, DateTime(2024, 1, 11), 'wallet-usd'));

    await tester.pumpWidget(
      _EntriesHost(
        wallets: allWallets,
        filters: SearchFilters(positiveCashFlow: false),
      ),
    );
    await tester.pump();
    expect(db.listCalls, 1);
    expect(db.listControllers.single.hasListener, isTrue);
    db.listControllers.last.add([outgoing]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('out'), findsOneWidget);
    expect(find.text('in'), findsNothing);

    // Currency/display changes with a plain filter reuse the cached query.
    appStateSettings['selectedWalletPk'] = 'wallet-eur';
    tester.state<_EntriesHostState>(find.byType(_EntriesHost)).rebuild();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(db.listCalls, 1);
    expect(db.listControllers.single.hasListener, isTrue);
    expect(find.text('out'), findsOneWidget);

    // A freshly constructed equivalent filter snapshot still hits the cache.
    final host = tester.state<_EntriesHostState>(find.byType(_EntriesHost));
    host.setFilters(SearchFilters(positiveCashFlow: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(db.listCalls, 1);
    expect(find.text('out'), findsOneWidget);

    // Switching the selector creates one new query and hides old rows.
    host.setFilters(SearchFilters(positiveCashFlow: true));
    await tester.pump();
    expect(db.listCalls, 2);
    expect(find.text('out'), findsNothing,
        reason: 'old selector rows must not linger while the new query loads');

    // A late emission from the old query must not resurrect old rows.
    db.listControllers.first.add([outgoing]);
    await tester.pump();
    expect(find.text('out'), findsNothing);

    db.listControllers.last.add([incoming]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('in'), findsOneWidget);
    expect(find.text('out'), findsNothing);

    // A currency-dependent filter invalidates when the display currency changes.
    host.setFilters(SearchFilters(amountRange: const RangeValues(-100, 100)));
    await tester.pump();
    expect(db.listCalls, 3);
    db.listControllers.last.add([outgoing]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    appStateSettings['selectedWalletPk'] = 'wallet-usd';
    host.rebuild();
    await tester.pump();
    expect(db.listCalls, 4,
        reason:
            'currency-dependent filters must invalidate on currency change');

    // In-place filter mutation is detected through the stored deep snapshot.
    host.filters.searchQuery = 'mutated';
    host.rebuild();
    await tester.pump();
    expect(db.listCalls, 5);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
