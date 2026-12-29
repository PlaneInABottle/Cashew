import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/budgetPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalLoadingProgress.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/lineGraph.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum LineGraphDisplay {
  Default30Days,
  CustomStartDate,
  Budget,
  AllTime,
}

class HomePageLineGraph extends StatelessWidget {
  const HomePageLineGraph({super.key, required this.selectedSlidingSelector});
  final int selectedSlidingSelector;
  @override
  Widget build(BuildContext context) {
    SearchFilters searchFilters = SearchFilters(
      expenseIncome:
          appStateSettings["homePageTransactionsListIncomeAndExpenseOnly"] ==
                  true
              ? [
                  if (selectedSlidingSelector == 2) ExpenseIncome.expense,
                  if (selectedSlidingSelector == 3) ExpenseIncome.income
                ]
              : [],
      positiveCashFlow:
          appStateSettings["homePageTransactionsListIncomeAndExpenseOnly"] ==
                  false
              ? selectedSlidingSelector == 2
                  ? false
                  : selectedSlidingSelector == 3
                      ? true
                      : null
              : null,
    );
    return KeepAliveClientMixin(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 13),
        child: Container(
          margin: EdgeInsetsDirectional.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadiusDirectional.all(Radius.circular(15)),
            color: getColor(context, "lightDarkAccentHeavyLight"),
            boxShadow: boxShadowCheck(boxShadowGeneral(context)),
          ),
          child: appStateSettings["lineGraphDisplayType"] ==
                  LineGraphDisplay.Default30Days.index
              ? PastSpendingGraph(
                  isIncome: null,
                  searchFilters: searchFilters,
                )
              : appStateSettings["lineGraphDisplayType"] ==
                      LineGraphDisplay.AllTime.index
                  ? PastSpendingGraph(
                      isIncome: null,
                      searchFilters: searchFilters,
                      allTimeUpToFirstTransaction: true,
                    )
                  : appStateSettings["lineGraphDisplayType"] ==
                          LineGraphDisplay.CustomStartDate.index
                      ? PastSpendingGraph(
                          isIncome: null,
                          searchFilters: searchFilters,
                          customStartDate: DateTime.parse(
                              appStateSettings["lineGraphStartDate"]),
                        )
                      : StreamBuilder<Budget>(
                          stream: database.getBudget(
                              appStateSettings["lineGraphReferenceBudgetPk"]
                                  .toString()),
                          builder: (context, snapshot) {
                            if (snapshot.hasData && snapshot.data != null) {
                              Budget budget = snapshot.data!;
                              return BudgetLineGraph(
                                key: ValueKey(budget.budgetPk),
                                budget: budget,
                                dateForRange: DateTime.now(),
                                budgetRange:
                                    getBudgetDate(budget, DateTime.now()),
                                isPastBudget: false,
                                selectedCategory: null,
                                showPastSpending: false,
                              );
                            }
                            return SizedBox.shrink();
                          },
                        ),
        ),
      ),
    );
  }
}

const int calculatePointsSyncTransactionLimit = 500;

Future<List<Pair>> calculatePointsForDisplay(
  CalculatePointsParams params, {
  bool allowSync = true,
}) {
  if (allowSync &&
      params.transactions.length <= calculatePointsSyncTransactionLimit) {
    return Future.value(calculatePoints(params));
  }
  return compute(calculatePoints, params);
}

bool _graphValueEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is double && b is double) {
    return a == b || (a.isNaN && b.isNaN);
  }
  if (a is DateTime && b is DateTime) {
    return a.microsecondsSinceEpoch == b.microsecondsSinceEpoch &&
        a.isUtc == b.isUtc;
  }
  if (a is DateTimeRange && b is DateTimeRange) {
    return _graphValueEquals(a.start, b.start) &&
        _graphValueEquals(a.end, b.end);
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_graphValueEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is FinanceDatabase || b is FinanceDatabase) return identical(a, b);
  return a == b;
}

int _graphValueHash(Object? value) {
  if (value is double && value.isNaN) return double.nan.hashCode;
  if (value is DateTime) {
    return Object.hash(value.microsecondsSinceEpoch, value.isUtc);
  }
  if (value is DateTimeRange) {
    return Object.hash(
        _graphValueHash(value.start), _graphValueHash(value.end));
  }
  if (value is List) return Object.hashAll(value.map(_graphValueHash));
  return value.hashCode;
}

class _GraphValueKey {
  _GraphValueKey(this.values);
  final List<Object?> values;

  @override
  bool operator ==(Object other) =>
      other is _GraphValueKey && _graphValueEquals(values, other.values);

  @override
  int get hashCode => Object.hashAll(values.map(_graphValueHash));
}

SearchFilters _cloneSearchFilters(SearchFilters filters) {
  return SearchFilters(
    walletPks: List<String>.of(filters.walletPks),
    categoryPks: List<String>.of(filters.categoryPks),
    subcategoryPks: filters.subcategoryPks == null
        ? null
        : List<String>.of(filters.subcategoryPks!),
    budgetPks: List<String?>.of(filters.budgetPks),
    excludedBudgetPks: List<String>.of(filters.excludedBudgetPks),
    objectivePks: List<String?>.of(filters.objectivePks),
    objectiveLoanPks: List<String?>.of(filters.objectiveLoanPks),
    expenseIncome: List<ExpenseIncome>.of(filters.expenseIncome),
    positiveCashFlow: filters.positiveCashFlow,
    paidStatus: List<PaidStatus>.of(filters.paidStatus),
    transactionTypes:
        List<TransactionSpecialType?>.of(filters.transactionTypes),
    budgetTransactionFilters:
        List<BudgetTransactionFilters>.of(filters.budgetTransactionFilters),
    methodAdded: List<MethodAdded?>.of(filters.methodAdded),
    amountRange: filters.amountRange == null
        ? null
        : RangeValues(filters.amountRange!.start, filters.amountRange!.end),
    dateTimeRange: filters.dateTimeRange == null
        ? null
        : DateTimeRange(
            start: filters.dateTimeRange!.start,
            end: filters.dateTimeRange!.end,
          ),
    searchQuery: filters.searchQuery,
    titleContains: filters.titleContains,
    noteContains: filters.noteContains,
  );
}

class _SearchFiltersSnapshot {
  _SearchFiltersSnapshot(SearchFilters filters)
      : queryFilters = _cloneSearchFilters(filters),
        values = [
          List<String>.unmodifiable(filters.walletPks),
          List<String>.unmodifiable(filters.categoryPks),
          filters.subcategoryPks == null
              ? null
              : List<String>.unmodifiable(filters.subcategoryPks!),
          List<String?>.unmodifiable(filters.budgetPks),
          List<String>.unmodifiable(filters.excludedBudgetPks),
          List<String?>.unmodifiable(filters.objectivePks),
          List<String?>.unmodifiable(filters.objectiveLoanPks),
          List<ExpenseIncome>.unmodifiable(filters.expenseIncome),
          filters.positiveCashFlow,
          List<PaidStatus>.unmodifiable(filters.paidStatus),
          List<TransactionSpecialType?>.unmodifiable(filters.transactionTypes),
          List<BudgetTransactionFilters>.unmodifiable(
              filters.budgetTransactionFilters),
          List<MethodAdded?>.unmodifiable(filters.methodAdded),
          filters.amountRange?.start,
          filters.amountRange?.end,
          filters.dateTimeRange?.start,
          filters.dateTimeRange?.end,
          filters.searchQuery,
          filters.titleContains,
          filters.noteContains,
        ];

  final SearchFilters queryFilters;
  final List<Object?> values;

  @override
  bool operator ==(Object other) =>
      other is _SearchFiltersSnapshot &&
      _graphValueEquals(values, other.values);

  @override
  int get hashCode => Object.hashAll(values.map(_graphValueHash));
}

class _EarliestLatestSnapshot {
  _EarliestLatestSnapshot({
    required this.databaseRef,
    required this.searchFilters,
  });

  final FinanceDatabase databaseRef;
  final _SearchFiltersSnapshot? searchFilters;
  late final _GraphValueKey key = _GraphValueKey([
    databaseRef,
    searchFilters,
  ]);

  @override
  bool operator ==(Object other) =>
      other is _EarliestLatestSnapshot && key == other.key;

  @override
  int get hashCode => key.hashCode;
}

List<Object?> _walletSemanticValues(AllWallets allWallets) {
  final wallets = List<TransactionWallet>.of(allWallets.list)
    ..sort((a, b) => a.walletPk.compareTo(b.walletPk));
  return [
    for (final wallet in wallets) [wallet.walletPk, wallet.currency],
  ];
}

List<Object?> _currencyRateValues(
  AllWallets allWallets,
  Object? selectedWalletPk,
) {
  final TransactionWallet? selectedWallet =
      allWallets.indexedByPk[selectedWalletPk];
  final Set<String> currencies = {};
  for (final wallet in allWallets.list) {
    if (wallet.currency != null) currencies.add(wallet.currency!);
  }
  if (selectedWallet?.currency != null) {
    currencies.add(selectedWallet!.currency!);
  }
  final sortedCurrencies = currencies.toList()..sort();
  return [
    for (final currency in sortedCurrencies)
      [
        currency,
        getCurrencyExchangeRate(
          currency,
          appStateSettingsPassed: appStateSettings,
        ),
      ],
  ];
}

Object? _selectedWalletPk() => appStateSettings["selectedWalletPk"];

class _WalletSelectorSnapshot {
  _WalletSelectorSnapshot({
    required this.allWallets,
    required this.selectedWalletPk,
    required this.currencyRates,
  });

  final AllWallets allWallets;
  final Object? selectedWalletPk;
  final List<Object?> currencyRates;

  late final List<Object?> _values = [
    _walletSemanticValues(allWallets),
    selectedWalletPk,
    allWallets.indexedByPk[selectedWalletPk] != null,
    allWallets.indexedByPk[selectedWalletPk]?.currency,
    allWallets.indexedByPk[selectedWalletPk]?.decimals,
    currencyRates,
  ];
  late final _GraphValueKey _key = _GraphValueKey(_values);

  @override
  bool operator ==(Object other) =>
      other is _WalletSelectorSnapshot && _key == other._key;

  @override
  int get hashCode => _key.hashCode;
}

class _PastSpendingGraphSnapshot {
  _PastSpendingGraphSnapshot({
    required this.databaseRef,
    required this.startDate,
    required this.endDate,
    required this.walletPks,
    required this.isIncome,
    required this.followCustomPeriodCycle,
    required this.cycleSettingsExtension,
    required this.forcedDateTimeRange,
    required this.searchFilters,
    required this.allTimeUpToFirstTransaction,
    required this.cycleSettingsValues,
    required this.allWallets,
    required this.walletSemanticValues,
    required this.selectedWalletPk,
    required this.selectedWalletExists,
    required this.selectedWalletCurrency,
    required this.currencyRates,
    required this.showCumulativeSpending,
    required this.ignorePastAmountSpent,
    required this.nowDay,
    required this.pointsSettingsPassed,
  });

  final FinanceDatabase databaseRef;
  final DateTime startDate;
  final DateTime endDate;
  final List<String>? walletPks;
  final bool? isIncome;
  final bool followCustomPeriodCycle;
  final String cycleSettingsExtension;
  final DateTimeRange? forcedDateTimeRange;
  final _SearchFiltersSnapshot? searchFilters;
  final bool allTimeUpToFirstTransaction;
  final List<Object?> cycleSettingsValues;
  final AllWallets allWallets;
  final List<Object?> walletSemanticValues;
  final Object? selectedWalletPk;
  final bool selectedWalletExists;
  final String? selectedWalletCurrency;
  final List<Object?> currencyRates;
  final bool showCumulativeSpending;
  final bool ignorePastAmountSpent;
  final DateTime nowDay;
  final Map<String, dynamic> pointsSettingsPassed;

  late final List<Object?> _values = [
    databaseRef,
    startDate,
    endDate,
    walletPks,
    isIncome,
    followCustomPeriodCycle,
    cycleSettingsExtension,
    forcedDateTimeRange,
    searchFilters,
    allTimeUpToFirstTransaction,
    cycleSettingsValues,
    walletSemanticValues,
    selectedWalletPk,
    selectedWalletExists,
    selectedWalletCurrency,
    currencyRates,
    showCumulativeSpending,
    ignorePastAmountSpent,
    nowDay,
  ];
  late final _GraphValueKey _key = _GraphValueKey(_values);

  @override
  bool operator ==(Object other) =>
      other is _PastSpendingGraphSnapshot && _key == other._key;

  @override
  int get hashCode => _key.hashCode;
}

class PastSpendingGraph extends StatefulWidget {
  const PastSpendingGraph({
    super.key,
    required this.isIncome,
    this.monthsToLoad = 1,
    this.customStartDate,
    this.customEndDate,
    this.walletPks,
    this.extraLeftPaddingIfSmall = 0,
    this.followCustomPeriodCycle = false,
    this.cycleSettingsExtension = "",
    this.searchFilters,
    this.forcedDateTimeRange,
    this.hideIfOnlyOneEntry = false,
    this.builder,
    this.allTimeUpToFirstTransaction = false,
  });
  final bool? isIncome;
  final int monthsToLoad;
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final List<String>? walletPks;
  final double extraLeftPaddingIfSmall;
  final bool followCustomPeriodCycle;
  final String cycleSettingsExtension;
  final SearchFilters? searchFilters;
  final DateTimeRange? forcedDateTimeRange;
  final bool hideIfOnlyOneEntry;
  final Widget Function(Widget)? builder;
  final bool allTimeUpToFirstTransaction;

  @override
  State<PastSpendingGraph> createState() => _PastSpendingGraphState();
}

class _PastSpendingGraphState extends State<PastSpendingGraph> {
  Stream<double?>? totalBeforeStream;
  Stream<List<Transaction>>? transactionsStream;
  Stream<EarliestLatestDateTime?>? earliestLatestStream;
  Future<List<Pair>>? pointsFuture;

  _EarliestLatestSnapshot? _earliestSnapshot;
  _PastSpendingGraphSnapshot? _graphSnapshot;
  AsyncSnapshot<List<Transaction>>? _lastTransactionSnapshot;
  double? _lastEffectiveTotal;

  void _resetGraphStreams() {
    _graphSnapshot = null;
    totalBeforeStream = null;
    transactionsStream = null;
    pointsFuture = null;
    _lastTransactionSnapshot = null;
    _lastEffectiveTotal = null;
  }

  void _syncEarliestStream() {
    final _SearchFiltersSnapshot? filters = widget.searchFilters == null
        ? null
        : _SearchFiltersSnapshot(widget.searchFilters!);
    final _EarliestLatestSnapshot snapshot = _EarliestLatestSnapshot(
      databaseRef: database,
      searchFilters: filters,
    );
    if (_earliestSnapshot == snapshot && earliestLatestStream != null) return;
    _earliestSnapshot = snapshot;
    earliestLatestStream = database.watchEarliestLatestTransactionDateTime(
      searchFilters: filters?.queryFilters,
    );
    _resetGraphStreams();
  }

  List<Object?> _cycleSettingsValues() {
    if (widget.forcedDateTimeRange != null || !widget.followCustomPeriodCycle) {
      return const [];
    }
    final extension = widget.cycleSettingsExtension;
    return [
      appStateSettings["selectedPeriodCycleType$extension"],
      appStateSettings["cyclePeriodLength$extension"],
      appStateSettings["cycleReoccurrence$extension"],
      appStateSettings["cycleStartDate$extension"],
      appStateSettings["customPeriodStartDate$extension"],
      appStateSettings["customPeriodEndDate$extension"],
      appStateSettings["customPeriodPastDays$extension"],
    ];
  }

  Map<String, dynamic> _pointsSettingsSnapshot() {
    Map<String, dynamic> copyMap(Object? value) {
      if (value is Map) {
        return {
          for (final entry in value.entries) entry.key.toString(): entry.value
        };
      }
      return <String, dynamic>{};
    }

    return {
      "selectedWalletPk": appStateSettings["selectedWalletPk"],
      "customCurrencyAmounts":
          copyMap(appStateSettings["customCurrencyAmounts"]),
      "cachedCurrencyExchange":
          copyMap(appStateSettings["cachedCurrencyExchange"]),
    };
  }

  _PastSpendingGraphSnapshot _buildGraphSnapshot(
    AllWallets allWallets, {
    DateTime? earliestTransactionDate,
    DateTime? latestTransactionDate,
  }) {
    final DateTime now = DateTime.now();
    final DateTime nowDay = now.justDay();
    DateTime? checkedStart = earliestTransactionDate ?? widget.customStartDate;
    if (widget.customStartDate?.isAfter(now) ?? false) {
      checkedStart = now;
    }
    final DateTime startDate = checkedStart != null
        ? checkedStart.justDay()
        : nowDay.justDay(monthOffset: -widget.monthsToLoad);
    final DateTime endDate =
        (widget.customEndDate ?? latestTransactionDate ?? now).justDay();

    final List<String>? walletPks =
        widget.walletPks == null || widget.walletPks!.isEmpty
            ? null
            : List<String>.unmodifiable(widget.walletPks!);
    final _SearchFiltersSnapshot? filters = widget.searchFilters == null
        ? null
        : _SearchFiltersSnapshot(widget.searchFilters!);
    final Object? selectedWalletPk = _selectedWalletPk();
    final TransactionWallet? selectedWallet =
        allWallets.indexedByPk[selectedWalletPk];
    final List<Object?> cycleSettingsValues = _cycleSettingsValues();

    return _PastSpendingGraphSnapshot(
      databaseRef: database,
      startDate: startDate,
      endDate: endDate,
      walletPks: walletPks,
      isIncome: widget.isIncome,
      followCustomPeriodCycle: widget.followCustomPeriodCycle,
      cycleSettingsExtension: widget.cycleSettingsExtension,
      forcedDateTimeRange: widget.forcedDateTimeRange,
      searchFilters: filters,
      allTimeUpToFirstTransaction: widget.allTimeUpToFirstTransaction,
      cycleSettingsValues: cycleSettingsValues,
      allWallets: allWallets,
      walletSemanticValues: _walletSemanticValues(allWallets),
      selectedWalletPk: selectedWalletPk,
      selectedWalletExists: selectedWallet != null,
      selectedWalletCurrency: selectedWallet?.currency,
      currencyRates: _currencyRateValues(allWallets, selectedWalletPk),
      showCumulativeSpending:
          appStateSettings["showCumulativeSpending"] == true,
      ignorePastAmountSpent: appStateSettings["ignorePastAmountSpent"] == true,
      nowDay: nowDay,
      pointsSettingsPassed: _pointsSettingsSnapshot(),
    );
  }

  Widget _buildLineChartStreams(
    BuildContext context,
    AllWallets allWallets, {
    DateTime? earliestTransactionDate,
    DateTime? latestTransactionDate,
  }) {
    final _PastSpendingGraphSnapshot snapshot = _buildGraphSnapshot(
      allWallets,
      earliestTransactionDate: earliestTransactionDate,
      latestTransactionDate: latestTransactionDate,
    );
    if (_graphSnapshot == null || _graphSnapshot != snapshot) {
      _graphSnapshot = snapshot;
      totalBeforeStream =
          database.getTotalBeforeStartDateInTimeRangeFromCategories(
        snapshot.startDate,
        [],
        true,
        true,
        snapshot.isIncome,
        null,
        null,
        walletPks: snapshot.walletPks,
        allWallets: snapshot.allWallets,
        followCustomPeriodCycle: snapshot.followCustomPeriodCycle,
        cycleSettingsExtension: snapshot.cycleSettingsExtension,
        searchFilters: snapshot.searchFilters?.queryFilters,
        forcedDateTimeRange: snapshot.forcedDateTimeRange,
      );
      transactionsStream = null;
      pointsFuture = null;
      _lastTransactionSnapshot = null;
      _lastEffectiveTotal = null;
    }

    return StreamBuilder<double?>(
      key: ValueKey<Object>(snapshot),
      stream: totalBeforeStream,
      builder: (context, snapshotTotalSpentBefore) {
        if (snapshotTotalSpentBefore.hasData) {
          final double totalSpentBefore = snapshot.ignorePastAmountSpent
              ? 0
              : snapshotTotalSpentBefore.data!;
          if (transactionsStream == null) {
            transactionsStream =
                database.getTransactionsInTimeRangeFromCategories(
              snapshot.startDate,
              snapshot.endDate,
              null,
              null,
              true,
              snapshot.isIncome,
              null,
              null,
              walletPks: snapshot.walletPks,
              followCustomPeriodCycle: snapshot.followCustomPeriodCycle,
              cycleSettingsExtension: snapshot.cycleSettingsExtension,
              searchFilters: snapshot.searchFilters?.queryFilters,
              forcedDateTimeRange: snapshot.forcedDateTimeRange,
            );
            pointsFuture = null;
            _lastTransactionSnapshot = null;
            _lastEffectiveTotal = null;
          }
          return StreamBuilder<List<Transaction>>(
            key: ValueKey<Object>(snapshot),
            stream: transactionsStream,
            builder: (context, transactionsSnapshot) {
              if (transactionsSnapshot.hasData) {
                final bool sameTransactionSnapshot =
                    identical(transactionsSnapshot, _lastTransactionSnapshot);
                if (pointsFuture == null ||
                    !sameTransactionSnapshot ||
                    _lastEffectiveTotal != totalSpentBefore) {
                  _lastTransactionSnapshot = transactionsSnapshot;
                  _lastEffectiveTotal = totalSpentBefore;
                  final CalculatePointsParams params = CalculatePointsParams(
                    transactions: transactionsSnapshot.data ?? [],
                    customStartDate: snapshot.startDate,
                    customEndDate: snapshot.endDate,
                    totalSpentBefore: totalSpentBefore,
                    isIncome: snapshot.isIncome,
                    allWallets: snapshot.allWallets,
                    showCumulativeSpending: snapshot.showCumulativeSpending,
                    appStateSettingsPassed: snapshot.pointsSettingsPassed,
                  );
                  pointsFuture = calculatePointsForDisplay(
                    params,
                    allowSync: !snapshot.allTimeUpToFirstTransaction,
                  );
                }
                return FutureBuilder<List<Pair>>(
                  future: pointsFuture,
                  builder: (context, snapshotPoints) {
                    Widget lineChartWidget;
                    if (snapshotPoints.hasData == false) {
                      lineChartWidget = IndeterminateProgressBar();
                    } else {
                      List<Pair> points = snapshotPoints.data ?? [];
                      if (points.length <= 1 &&
                          widget.hideIfOnlyOneEntry == true) {
                        return SizedBox.shrink();
                      }
                      lineChartWidget = LineChartWrapper(
                        points: [points],
                        isCurved: true,
                        extraLeftPaddingIfSmall: widget.extraLeftPaddingIfSmall,
                        amountBefore: totalSpentBefore,
                        endDate: snapshot.endDate,
                      );
                    }
                    if (widget.builder != null) {
                      return widget.builder!(lineChartWidget);
                    } else {
                      return lineChartWidget;
                    }
                  },
                );
              }
              return SizedBox.shrink();
            },
          );
        }
        return SizedBox.shrink();
      },
    );
  }

  Widget _buildWithAllWallets(BuildContext context, AllWallets allWallets) {
    if (widget.allTimeUpToFirstTransaction) {
      _syncEarliestStream();
      return StreamBuilder<EarliestLatestDateTime?>(
        key: ValueKey<Object?>(_earliestSnapshot),
        stream: earliestLatestStream,
        builder: (context, snapshot) {
          if (snapshot.hasData == false) return SizedBox.shrink();
          return _buildLineChartStreams(
            context,
            allWallets,
            earliestTransactionDate: snapshot.data?.earliest,
            latestTransactionDate: snapshot.data?.latest,
          );
        },
      );
    }
    if (_earliestSnapshot != null || earliestLatestStream != null) {
      _earliestSnapshot = null;
      earliestLatestStream = null;
      _resetGraphStreams();
    }
    return _buildLineChartStreams(context, allWallets);
  }

  @override
  Widget build(BuildContext context) {
    return Selector<AllWallets, _WalletSelectorSnapshot>(
      selector: (context, allWallets) {
        final Object? selectedWalletPk = _selectedWalletPk();
        return _WalletSelectorSnapshot(
          allWallets: allWallets,
          selectedWalletPk: selectedWalletPk,
          currencyRates: _currencyRateValues(allWallets, selectedWalletPk),
        );
      },
      builder: (context, walletSnapshot, child) {
        final AllWallets allWallets =
            Provider.of<AllWallets>(context, listen: false);
        return _buildWithAllWallets(context, allWallets);
      },
    );
  }
}

class CalculatePointsParams {
  final List<Transaction> transactions;
  final DateTime customStartDate;
  final DateTime customEndDate;
  final double totalSpentBefore;
  final bool? isIncome;
  final bool? removeBalanceCorrection;
  final AllWallets allWallets;
  final bool showCumulativeSpending;
  final Map<String, dynamic> appStateSettingsPassed;
  final bool invertPolarity;
  final bool cycleThroughAllDays;
  final bool isPaidOnly;

  CalculatePointsParams({
    required this.transactions,
    required this.customStartDate,
    required this.customEndDate,
    required this.totalSpentBefore,
    required this.isIncome,
    this.removeBalanceCorrection = null,
    required this.allWallets,
    required this.showCumulativeSpending,
    required this.appStateSettingsPassed,
    this.invertPolarity = false,
    this.cycleThroughAllDays = false,
    this.isPaidOnly = false,
  });
}

List<Pair> calculatePoints(CalculatePointsParams p) {
  double cumulativeTotal = p.totalSpentBefore;
  List<Pair> points = [];
  Map<DateTime, double> dailyTotals = {};
  double transactionsBeforeStartDateTotal = 0;
  int invertPolarity = p.invertPolarity ? -1 : 1;

  for (Transaction transaction in p.transactions) {
    // Remove balance correction transactions if not showing all transactions
    if (p.isIncome != null && transaction.categoryFk == "0") continue;

    if (p.removeBalanceCorrection == true && transaction.categoryFk == "0")
      continue;

    if (p.isPaidOnly && transaction.paid == false) continue;

    DateTime day = transaction.dateCreated.justDay();
    final double amountRatio = amountRatioToPrimaryCurrencyGivenPk(
      p.allWallets,
      transaction.walletFk,
      appStateSettingsPassed: p.appStateSettingsPassed,
    );
    double amount = transaction.amount * amountRatio * invertPolarity;

    if (p.customStartDate.millisecondsSinceEpoch >
        transaction.dateCreated.millisecondsSinceEpoch) {
      transactionsBeforeStartDateTotal +=
          (transaction.amount * amountRatio) * invertPolarity;
    }

    dailyTotals[day] = (dailyTotals[day] ?? 0) + amount;
  }

  cumulativeTotal += transactionsBeforeStartDateTotal;

  if (p.cycleThroughAllDays) {
    int index = -1;
    for (DateTime indexDay = p.customStartDate;
        indexDay.compareTo(p.customEndDate) <= 0;
        indexDay = indexDay.justDay(dayOffset: 1)) {
      index++;
      if (indexDay == p.customStartDate) {
        indexDay = p.customStartDate.justDay();
      }

      double totalForDay = dailyTotals[indexDay] ?? 0;
      cumulativeTotal += totalForDay;
      points.add(
        Pair(
          index.toDouble(),
          p.showCumulativeSpending ? cumulativeTotal : totalForDay,
          dateTime: indexDay,
        ),
      );
    }
  } else {
    // Higher number is more resolution!
    // Means for every resolutionThreshold point, it will skip one
    double resolutionThreshold = 500;
    double resolution =
        (dailyTotals.length / resolutionThreshold).round().toDouble();
    if (resolution <= 1) resolution = 1;

    DateTime customStartDateStatic = p.customStartDate.justDay();

    DateTime customEndDateStatic = p.customEndDate.justDay();

    final List<DateTime> filteredDates = dailyTotals.keys
        .where((date) =>
            !date.isBefore(customStartDateStatic) &&
            !date.isAfter(customEndDateStatic))
        .toList();

    if (!filteredDates.contains(customStartDateStatic))
      filteredDates.add(customStartDateStatic);

    if (!filteredDates.contains(customEndDateStatic))
      filteredDates.insert(0, customEndDateStatic);

    // We assume the transactions are passed in in order!

    for (int i = filteredDates.length - 1; i >= 0; i--) {
      DateTime indexDay = filteredDates[i];
      int index = indexDay.difference(customStartDateStatic).inDays;
      double totalForDay = dailyTotals[indexDay] ?? 0;
      cumulativeTotal += totalForDay;
      if (indexDay != customStartDateStatic &&
          indexDay != customEndDateStatic &&
          index % resolution >= 1) continue;
      points.add(
        Pair(
          index.toDouble(),
          p.showCumulativeSpending ? cumulativeTotal : totalForDay,
          dateTime: indexDay,
        ),
      );
    }
  }

  return points;
}
