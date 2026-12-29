import 'package:budget/database/tables.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/transactionEntries.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _ControllableFinanceDatabase extends FinanceDatabase {
  _ControllableFinanceDatabase() : super(NativeDatabase.memory());

  int listRequestCount = 0;
  int netRequestCount = 0;
  bool failFirstListRequest = false;
  bool failFirstNetRequest = false;
  List<TransactionWithCategory> listResult = const [];
  double netTotal = 0;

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
    listRequestCount++;
    if (failFirstListRequest && listRequestCount == 1) {
      return Stream<List<TransactionWithCategory>>.error(
        StateError('SQLITE_CORRUPT: raw database detail'),
      );
    }
    return Stream<List<TransactionWithCategory>>.value(listResult);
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
    netRequestCount++;
    if (failFirstNetRequest && netRequestCount == 1) {
      return Stream<double?>.error(
        StateError('SQLITE_CORRUPT: raw database detail'),
      );
    }
    return Stream<double?>.value(netTotal);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> defaultSettings;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    await loadLanguageNamesJSON();
    defaultSettings = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = Map<String, dynamic>.from(defaultSettings);
    appStateSettings['selectedWalletPk'] = 'wallet-1';
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1};
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-20';
    appStateSettings['netSpendingDayTotal'] = false;
    globalTransactionsListedOnPageID.clear();
    globalSelectedID.value = {};
    globalCollapsedFutureID.value = {};
  });

  TransactionWithCategory sampleTransaction() {
    final now = DateTime.now();
    return TransactionWithCategory(
      category: TransactionCategory(
        categoryPk: 'cat-1',
        name: 'Food',
        dateCreated: now,
        order: 0,
        income: false,
      ),
      transaction: Transaction(
        transactionPk: 'tx-1',
        name: 'Coffee',
        amount: -5,
        note: 'Morning',
        categoryFk: 'cat-1',
        walletFk: 'wallet-1',
        dateCreated: now,
        income: false,
        paid: true,
        skipPaid: false,
      ),
      objectiveLoan: null,
    );
  }

  AllWallets sampleWallets() {
    final wallet = TransactionWallet(
      walletPk: 'wallet-1',
      name: 'Cash',
      dateCreated: DateTime.now(),
      order: 0,
      currency: 'usd',
      decimals: 2,
    );
    return AllWallets(
      list: [wallet],
      indexedByPk: {'wallet-1': wallet},
    );
  }

  Widget buildApp({
    required Widget body,
    required AllWallets allWallets,
    Locale locale = const Locale('en'),
  }) {
    return EasyLocalization(
      key: ValueKey('easy-${locale.toLanguageTag()}'),
      supportedLocales: const [Locale('en'), Locale('tr')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: locale,
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => MaterialApp(
          locale: locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          ),
          home: Provider<AllWallets>.value(
            value: allWallets,
            child: Scaffold(body: body),
          ),
        ),
      ),
    );
  }

  testWidgets('parsed amount chip opens filters without a date picker',
      (tester) async {
    final db = _ControllableFinanceDatabase();
    database = db;
    addTearDown(db.close);
    var opened = 0;
    await tester.pumpWidget(buildApp(
      allWallets: sampleWallets(),
      body: AppliedFilterChips(
        searchFilters: SearchFilters(searchQuery: '123'),
        openFiltersSelection: () => opened++,
        clearSearchFilters: () {},
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('= 123'));
    expect(opened, 1);
  });

  testWidgets('date-only chip opens date picker instead of filters',
      (tester) async {
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    addTearDown(db.close);
    var filtersOpened = 0;
    var dateOpened = 0;
    await tester.pumpWidget(buildApp(
      allWallets: sampleWallets(),
      body: AppliedFilterChips(
        searchFilters: SearchFilters(
          dateTimeRange: DateTimeRange(
            start: DateTime(2026, 12, 1),
            end: DateTime(2026, 12, 10),
          ),
        ),
        openFiltersSelection: () => filtersOpened++,
        openSelectDate: () => dateOpened++,
        clearSearchFilters: () {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(AppliedFilterChip), findsOneWidget);
    await tester.tap(find.byType(AppliedFilterChip));
    await tester.pump();
    expect(dateOpened, 1);
    expect(filtersOpened, 0);
  });

  testWidgets('shared and added budget filter chips have distinct labels',
      (tester) async {
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    addTearDown(db.close);
    await tester.pumpWidget(buildApp(
      allWallets: sampleWallets(),
      body: AppliedFilterChips(
        searchFilters: SearchFilters(budgetTransactionFilters: [
          BudgetTransactionFilters.sharedToOtherBudget,
          BudgetTransactionFilters.addedToOtherBudget,
        ]),
        openFiltersSelection: () {},
        clearSearchFilters: () {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(AppliedFilterChip), findsNWidgets(2));
    expect(find.text('Shared to other budgets'), findsOneWidget);
    expect(find.text('Added to other budgets'), findsOneWidget);
  });

  testWidgets(
      'list stream error shows localized retry and clears stale selection ids',
      (tester) async {
    final db = _ControllableFinanceDatabase()
      ..failFirstListRequest = true
      ..listResult = [sampleTransaction()];
    database = db;
    addTearDown(db.close);
    globalTransactionsListedOnPageID['transactions-list'] = ['stale-tx'];

    await tester.pumpWidget(
      buildApp(
        allWallets: sampleWallets(),
        body: CustomScrollView(
          slivers: [
            TransactionEntries(
              DateTime.now(),
              DateTime.now(),
              listID: 'transactions-list',
              renderType: TransactionEntriesRenderType.slivers,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('transaction-entries-error')), findsOneWidget);
    expect(
      find.text('Could not load transactions. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('SQLITE_CORRUPT'), findsNothing);
    expect(
      globalTransactionsListedOnPageID.containsKey('transactions-list'),
      isFalse,
    );

    await tester.tap(find.byKey(const Key('transaction-entries-retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('transaction-entries-error')), findsNothing);
    expect(find.text('Coffee'), findsOneWidget);
    expect(
      globalTransactionsListedOnPageID['transactions-list'],
      ['tx-1'],
    );
    expect(db.listRequestCount, 2);
  });

  testWidgets(
      'outer net total stream error shows localized retry in non-sliver layout',
      (tester) async {
    appStateSettings['netSpendingDayTotal'] = true;
    final db = _ControllableFinanceDatabase()
      ..failFirstNetRequest = true
      ..listResult = [sampleTransaction()];
    database = db;
    addTearDown(db.close);
    globalTransactionsListedOnPageID['home-list'] = ['stale-tx'];

    await tester.pumpWidget(
      buildApp(
        locale: const Locale('tr'),
        allWallets: sampleWallets(),
        body: SingleChildScrollView(
          child: TransactionEntries(
            DateTime.now(),
            DateTime.now(),
            listID: 'home-list',
            renderType:
                TransactionEntriesRenderType.implicitlyAnimatedNonSlivers,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('transaction-entries-error')), findsOneWidget);
    expect(
      find.text('İşlemler yüklenemedi. Lütfen tekrar dene.'),
      findsOneWidget,
    );
    expect(find.text('Tekrar dene'), findsOneWidget);
    expect(find.textContaining('SQLITE_CORRUPT'), findsNothing);
    expect(
      globalTransactionsListedOnPageID.containsKey('home-list'),
      isFalse,
    );

    await tester.tap(find.byKey(const Key('transaction-entries-retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('transaction-entries-error')), findsNothing);
    expect(find.text('Coffee'), findsOneWidget);
    expect(globalTransactionsListedOnPageID['home-list'], ['tx-1']);
    expect(db.netRequestCount, 2);
    expect(db.listRequestCount, 1);
  });
}
