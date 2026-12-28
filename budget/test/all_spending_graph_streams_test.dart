import 'dart:async';
import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _CountingFinanceDatabase extends FinanceDatabase {
  _CountingFinanceDatabase() : super(NativeDatabase.memory());

  int watchTotalWithCountCalls = 0;
  int watchTotalNetBeforeStartDateCalls = 0;
  final List<bool?> positiveCashFlowFilters = [];

  @override
  Stream<TotalWithCount?> watchTotalWithCountOfWallet({
    bool? isIncome = null,
    DateTime? startDate,
    required AllWallets allWallets,
    bool followCustomPeriodCycle = false,
    String cycleSettingsExtension = "",
    SearchFilters? searchFilters,
    DateTimeRange? forcedDateTimeRange,
    bool includeBalanceCorrection = false,
    bool onlyIncomeAndExpense = false,
    bool useAbsoluteSum = false,
  }) {
    watchTotalWithCountCalls++;
    positiveCashFlowFilters.add(searchFilters?.positiveCashFlow);
    return super.watchTotalWithCountOfWallet(
      isIncome: isIncome,
      startDate: startDate,
      allWallets: allWallets,
      followCustomPeriodCycle: followCustomPeriodCycle,
      cycleSettingsExtension: cycleSettingsExtension,
      searchFilters: searchFilters,
      forcedDateTimeRange: forcedDateTimeRange,
      includeBalanceCorrection: includeBalanceCorrection,
      onlyIncomeAndExpense: onlyIncomeAndExpense,
      useAbsoluteSum: useAbsoluteSum,
    );
  }

  @override
  Stream<double?> watchTotalNetBeforeStartDate({
    required SearchFilters? searchFilters,
    required AllWallets allWallets,
    required DateTime startDate,
    required bool? isIncome,
  }) {
    watchTotalNetBeforeStartDateCalls++;
    positiveCashFlowFilters.add(searchFilters?.positiveCashFlow);
    return super.watchTotalNetBeforeStartDate(
      searchFilters: searchFilters,
      allWallets: allWallets,
      startDate: startDate,
      isIncome: isIncome,
    );
  }
}

class _GraphTestHost extends StatefulWidget {
  const _GraphTestHost({
    required this.initialWallets,
    required this.walletsStream,
    this.initialFilters,
  });

  final AllWallets initialWallets;
  final Stream<AllWallets> walletsStream;
  final SearchFilters? initialFilters;

  @override
  State<_GraphTestHost> createState() => _GraphTestHostState();
}

class _GraphTestHostState extends State<_GraphTestHost> {
  SearchFilters? filters;
  DateTimeRange? selectedRange;
  int tapCount = 0;

  @override
  void initState() {
    super.initState();
    filters = widget.initialFilters;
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
              body: CustomScrollView(
                slivers: [
                  AllSpendingPastSpendingGraph(
                    searchFilters: filters,
                    selectedDateTimeRange: selectedRange,
                    appStateSettingsNetAllSpendingTotal: false,
                    onEntryTapped: (range, index) {
                      tapCount++;
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
          categoryPk: const Value('category-1'),
          name: 'Food',
          order: 0,
        ),
      );
  return db;
}

AllWallets _walletsFor(List<TransactionWallet> wallets) {
  return AllWallets(
    list: wallets,
    indexedByPk: {
      for (final TransactionWallet wallet in wallets) wallet.walletPk: wallet,
    },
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
    appStateSettings = jsonDecode(jsonEncode(defaultSettings));
    appStateSettings['selectedWalletPk'] = 'wallet-1';
    appStateSettings['previewDemo'] = true;
    appStateSettings['customNumberFormat'] = true;
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 2};
  });

  group('SearchFilters.copyWith positiveCashFlow', () {
    test('preserves positiveCashFlow unless explicitly forced', () {
      final filters = SearchFilters(
        positiveCashFlow: true,
        searchQuery: 'coffee',
      );
      expect(filters.copyWith(searchQuery: 'tea').positiveCashFlow, isTrue);
      expect(filters.copyWith(positiveCashFlow: null).positiveCashFlow, isTrue);
      expect(
        filters.copyWith(positiveCashFlow: false).positiveCashFlow,
        isFalse,
      );
      expect(
        filters
            .copyWith(forceSetPositiveCashFlow: true, positiveCashFlow: null)
            .positiveCashFlow,
        isNull,
      );
      expect(
        filters
            .copyWith(forceSetPositiveCashFlow: true, positiveCashFlow: false)
            .positiveCashFlow,
        isFalse,
      );
      expect(
        filters.copyWith(forceSetPositiveCashFlow: true).positiveCashFlow,
        isNull,
      );
    });
  });

  group('AllSpendingPastSpendingGraph streams', () {
    Future<
        (
          _CountingFinanceDatabase,
          _GraphTestHostState,
          StreamController<AllWallets>
        )> pumpGraph(
      WidgetTester tester, {
      SearchFilters? initialFilters,
    }) async {
      tester.view.physicalSize = const Size(420, 1200);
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
      final allWallets = _walletsFor(wallets);
      final walletsController = StreamController<AllWallets>.broadcast();

      await tester.pumpWidget(
        _GraphTestHost(
          initialWallets: allWallets,
          walletsStream: walletsController.stream,
          initialFilters: initialFilters,
        ),
      );
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final host =
          tester.state<_GraphTestHostState>(find.byType(_GraphTestHost));
      return (db, host, walletsController);
    }

    testWidgets('unrelated rebuild keeps all 24+2 live streams',
        (tester) async {
      final filters = SearchFilters(
        positiveCashFlow: true,
        subcategoryPks: null,
        searchQuery: 'coffee',
      );
      final (db, host, _) = await pumpGraph(
        tester,
        initialFilters: filters,
      );

      expect(db.watchTotalWithCountCalls, 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 2);
      expect(db.positiveCashFlowFilters, everyElement(isTrue));

      final dynamic graphState = tester.state(
        find.byType(AllSpendingPastSpendingGraph, skipOffstage: false),
      );
      final dynamic beforeIncomeStream = graphState.mergedStreamsIncome;
      final dynamic beforeExpenseStream = graphState.mergedStreamsExpense;
      final dynamic beforeNetStream = graphState.mergedStreamsNet;
      final dynamic beforeNetBeforeExpense =
          graphState.totalNetBeforeExpenseStream;
      final dynamic beforeNetBeforeIncome =
          graphState.totalNetBeforeIncomeStream;
      final int beforeTaps = host.tapCount;

      host.filters = SearchFilters(
        walletPks: const [],
        categoryPks: const [],
        subcategoryPks: null,
        budgetPks: const [],
        excludedBudgetPks: const [],
        objectivePks: const [],
        objectiveLoanPks: const [],
        expenseIncome: const [],
        positiveCashFlow: true,
        paidStatus: const [],
        transactionTypes: const [],
        budgetTransactionFilters: const [],
        methodAdded: const [],
        dateTimeRange: DateTimeRange(
          start: DateTime(2020, 1, 1),
          end: DateTime(2020, 2, 1),
        ),
        searchQuery: 'coffee',
      );
      host.selectedRange = DateTimeRange(
        start: DateTime(2020, 1, 1),
        end: DateTime(2020, 2, 1),
      );
      host.rebuild();
      await tester.pump(const Duration(milliseconds: 100));

      expect(db.watchTotalWithCountCalls, 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 2);
      expect(identical(graphState.mergedStreamsIncome, beforeIncomeStream),
          isTrue);
      expect(
        identical(graphState.mergedStreamsExpense, beforeExpenseStream),
        isTrue,
      );
      expect(identical(graphState.mergedStreamsNet, beforeNetStream), isTrue);
      expect(
        identical(
          graphState.totalNetBeforeExpenseStream,
          beforeNetBeforeExpense,
        ),
        isTrue,
      );
      expect(
        identical(
          graphState.totalNetBeforeIncomeStream,
          beforeNetBeforeIncome,
        ),
        isTrue,
      );
      expect(host.tapCount, beforeTaps);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('mutable filters and relevant changes reload all streams',
        (tester) async {
      final filters = SearchFilters(
        positiveCashFlow: true,
        subcategoryPks: null,
      );
      final (db, host, _) = await pumpGraph(
        tester,
        initialFilters: filters,
      );
      expect(db.watchTotalWithCountCalls, 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 2);

      filters.searchQuery = 'mutated in place';
      host.rebuild();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.watchTotalWithCountCalls, 48);
      expect(db.watchTotalNetBeforeStartDateCalls, 4);
      expect(db.positiveCashFlowFilters.sublist(24), everyElement(isTrue));

      filters.subcategoryPks = [];
      host.rebuild();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.watchTotalWithCountCalls, 72);
      expect(db.watchTotalNetBeforeStartDateCalls, 6);

      filters.positiveCashFlow = false;
      host.rebuild();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.watchTotalWithCountCalls, 96);
      expect(db.watchTotalNetBeforeStartDateCalls, 8);
      expect(db.positiveCashFlowFilters.sublist(78), everyElement(isFalse));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('load more reloads with the expanded period ranges',
        (tester) async {
      final (db, _, _) = await pumpGraph(tester);
      expect(db.watchTotalWithCountCalls, 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 2);

      final dynamic graphState = tester.state(
        find.byType(AllSpendingPastSpendingGraph, skipOffstage: false),
      );
      expect(graphState.amountLoaded, 8);
      graphState.amountLoadedPressedOnce = false;
      final Finder viewMore =
          find.widgetWithText(LowKeyButton, 'View More', skipOffstage: false);
      expect(viewMore, findsOneWidget);

      tester.widget<LowKeyButton>(viewMore).onTap();
      await tester.pump(const Duration(milliseconds: 50));
      expect(graphState.amountLoaded, 8);
      expect(db.watchTotalWithCountCalls, 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 2);

      tester.widget<LowKeyButton>(viewMore).onTap();
      await tester.pump(const Duration(milliseconds: 50));
      expect(graphState.amountLoaded, 11);
      expect(db.watchTotalWithCountCalls, 24 + 11 * 3);
      expect(db.watchTotalNetBeforeStartDateCalls, 4);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('wallet and rate changes reload streams', (tester) async {
      final (db, host, walletsController) = await pumpGraph(tester);
      expect(db.watchTotalWithCountCalls, 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 2);

      appStateSettings['customCurrencyAmounts'] = {'usd': 3};
      host.rebuild();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.watchTotalWithCountCalls, 48);
      expect(db.watchTotalNetBeforeStartDateCalls, 4);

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
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.watchTotalWithCountCalls, 48 + 24);
      expect(db.watchTotalNetBeforeStartDateCalls, 6);

      late _CountingFinanceDatabase replacementDb;
      await tester.runAsync(() async {
        replacementDb = await _createTestDatabase();
      });
      database = replacementDb;
      host.rebuild();
      await tester.pump(const Duration(milliseconds: 50));
      expect(db.watchTotalWithCountCalls, 48 + 24);
      expect(replacementDb.watchTotalWithCountCalls, 24);
      expect(replacementDb.watchTotalNetBeforeStartDateCalls, 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('live stream emissions update totals after a transaction',
        (tester) async {
      final (db, _, _) = await pumpGraph(tester);
      expect(find.textContaining('4,321', skipOffstage: false), findsNothing);

      await tester.runAsync(() async {
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                name: 'Expensive thing',
                amount: -4321,
                note: '',
                categoryFk: 'category-1',
                walletFk: const Value('wallet-1'),
                dateCreated: Value(DateTime.now()),
                paid: const Value(true),
                income: const Value(false),
              ),
            );
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('4,321', skipOffstage: false), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    });
  });
}
