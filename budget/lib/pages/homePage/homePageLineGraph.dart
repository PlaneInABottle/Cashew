import 'dart:async';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/budgetPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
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

bool _searchFiltersUseCurrency(_SearchFiltersSnapshot? filters) {
  if (filters == null) return false;
  return filters.queryFilters.amountRange != null;
}

Stream<T> _guardedStream<T>(Stream<T> source, bool Function() isCurrent) {
  late StreamController<T> controller;
  StreamSubscription<T>? subscription;
  controller = StreamController<T>(
    onListen: () {
      if (!isCurrent()) return;
      subscription = source.listen(
        (T data) {
          if (isCurrent()) controller.add(data);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (isCurrent()) controller.addError(error, stackTrace);
        },
        onDone: () {
          if (isCurrent()) controller.close();
        },
      );
    },
    onCancel: () async {
      await subscription?.cancel();
      subscription = null;
    },
  );
  return controller.stream;
}

bool _isFreshStreamSnapshot<T>(AsyncSnapshot<T> snapshot) {
  return snapshot.hasData &&
      (snapshot.connectionState == ConnectionState.active ||
          snapshot.connectionState == ConnectionState.done);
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
    required this.selectedWalletDecimals,
    required this.selectedWalletSymbol,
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
  final int? selectedWalletDecimals;
  final String? selectedWalletSymbol;
  final List<Object?> currencyRates;
  final bool showCumulativeSpending;
  final bool ignorePastAmountSpent;
  final DateTime nowDay;
  final Map<String, dynamic> pointsSettingsPassed;

  // Row queries only depend on real query inputs. The selected display wallet
  // is a pure display choice and is omitted unless a filter is currency
  // dependent. Exchange-rate/wallet conversion inputs remain part of the key
  // so currency-rate changes still invalidate (and a currency-dependent filter
  // such as amountRange also includes the selected display currency).
  late final _GraphValueKey queryKey = _GraphValueKey([
    databaseRef,
    startDate,
    endDate,
    walletPks,
    isIncome,
    followCustomPeriodCycle,
    cycleSettingsExtension,
    cycleSettingsValues,
    forcedDateTimeRange,
    searchFilters,
    walletSemanticValues,
    currencyRates,
    if (_searchFiltersUseCurrency(searchFilters))
      [selectedWalletPk, selectedWalletCurrency],
  ]);

  late final _GraphValueKey baseCalcKey = _GraphValueKey([
    queryKey,
    ignorePastAmountSpent,
    showCumulativeSpending,
  ]);

  late final _GraphValueKey totalKey = _GraphValueKey([
    queryKey,
    selectedWalletExists,
    selectedWalletCurrency,
    ignorePastAmountSpent,
  ]);

  late final _GraphValueKey pointsKey = _GraphValueKey([
    totalKey,
    showCumulativeSpending,
  ]);

  late final _GraphValueKey displayIdentity = _GraphValueKey([
    selectedWalletExists,
    selectedWalletCurrency,
    selectedWalletDecimals,
    selectedWalletSymbol,
  ]);

  late final _GraphValueKey chartIdentity = _GraphValueKey([
    queryKey,
    displayIdentity,
  ]);
}

class _ScaledGraphPoints {
  _ScaledGraphPoints({required this.points, required this.totalBefore});
  final List<Pair> points;
  final double totalBefore;
}

class _GraphGeometryPlaceholder extends StatelessWidget {
  const _GraphGeometryPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, top: 18, right: 7),
        height: MediaQuery.sizeOf(context).width > 700 ? 300 : 175,
      ),
    );
  }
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
  int _earliestGeneration = 0;
  EarliestLatestDateTime? _earliestData;

  _GraphValueKey? _queryKey;
  _GraphValueKey? _totalKey;
  _GraphValueKey? _lastPointsRequestKey;
  double? _lastPointsRequestTotalBefore;
  List<Transaction>? _lastPointsRequestTransactions;
  int _queryGeneration = 0;
  int _totalGeneration = 0;
  int _pointsGeneration = 0;

  List<Pair>? _shownPoints;
  double? _shownTotalBefore;
  _PastSpendingGraphSnapshot? _shownSnapshot;
  bool _hasShownChart = false;

  void _resetGraphStreams() {
    _queryKey = null;
    _totalKey = null;
    totalBeforeStream = null;
    transactionsStream = null;
    pointsFuture = null;
    _lastPointsRequestKey = null;
    _lastPointsRequestTotalBefore = null;
    _lastPointsRequestTransactions = null;
    _queryGeneration++;
    _totalGeneration++;
    _pointsGeneration++;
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
    _earliestGeneration++;
    final int generation = _earliestGeneration;
    earliestLatestStream = _guardedStream(
      database.watchEarliestLatestTransactionDateTime(
        searchFilters: filters?.queryFilters,
      ),
      () => mounted && _earliestGeneration == generation,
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
    final String? selectedWalletSymbol = selectedWallet?.currency == null
        ? ""
        : getCurrencyString(
            allWallets,
            currencyKey: selectedWallet!.currency,
          );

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
      selectedWalletDecimals: selectedWallet?.decimals,
      selectedWalletSymbol: selectedWalletSymbol,
      currencyRates: _currencyRateValues(allWallets, selectedWalletPk),
      showCumulativeSpending:
          appStateSettings["showCumulativeSpending"] == true,
      ignorePastAmountSpent: appStateSettings["ignorePastAmountSpent"] == true,
      nowDay: nowDay,
      pointsSettingsPassed: _pointsSettingsSnapshot(),
    );
  }

  void _ensureStreams(_PastSpendingGraphSnapshot snapshot) {
    if (_queryKey != snapshot.queryKey) {
      _queryKey = snapshot.queryKey;
      _queryGeneration++;
      final int generation = _queryGeneration;
      transactionsStream = _guardedStream(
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
        ),
        () => mounted && _queryGeneration == generation,
      );
      pointsFuture = null;
      _lastPointsRequestKey = null;
      _lastPointsRequestTotalBefore = null;
      _lastPointsRequestTransactions = null;
      _pointsGeneration++;
    }
    if (_totalKey != snapshot.totalKey) {
      _totalKey = snapshot.totalKey;
      _totalGeneration++;
      final int generation = _totalGeneration;
      totalBeforeStream = _guardedStream(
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
          appStateSettingsPassed: snapshot.pointsSettingsPassed,
        ),
        () => mounted && _totalGeneration == generation,
      );
      pointsFuture = null;
      _lastPointsRequestKey = null;
      _lastPointsRequestTotalBefore = null;
      _lastPointsRequestTransactions = null;
      _pointsGeneration++;
    }
  }

  double _currencyRateFor(
    _PastSpendingGraphSnapshot snapshot,
    String? currency,
  ) {
    if (currency == null) return 1.0;
    return getCurrencyExchangeRate(
      currency,
      appStateSettingsPassed: snapshot.pointsSettingsPassed,
    );
  }

  _ScaledGraphPoints? _scaleShownPointsIfPureCurrencyChange(
    _PastSpendingGraphSnapshot snapshot,
  ) {
    final _PastSpendingGraphSnapshot? shownSnapshot = _shownSnapshot;
    final List<Pair>? shownPoints = _shownPoints;
    final double? shownTotal = _shownTotalBefore;
    if (shownSnapshot == null || shownPoints == null || shownTotal == null) {
      return null;
    }
    if (shownSnapshot.queryKey != snapshot.queryKey) return null;
    if (shownSnapshot.baseCalcKey != snapshot.baseCalcKey) return null;
    if (shownSnapshot.selectedWalletExists != snapshot.selectedWalletExists) {
      if (shownSnapshot.selectedWalletExists || snapshot.selectedWalletExists) {
        return null;
      }
    }
    double factor = 1.0;
    if (shownSnapshot.selectedWalletCurrency !=
        snapshot.selectedWalletCurrency) {
      if (!shownSnapshot.selectedWalletExists ||
          !snapshot.selectedWalletExists) {
        return null;
      }
      final double oldRate = _currencyRateFor(
        shownSnapshot,
        shownSnapshot.selectedWalletCurrency,
      );
      final double newRate = _currencyRateFor(
        snapshot,
        snapshot.selectedWalletCurrency,
      );
      if (!oldRate.isFinite ||
          !newRate.isFinite ||
          oldRate <= 0 ||
          newRate <= 0) {
        return null;
      }
      factor = newRate / oldRate;
    }
    final List<Pair> scaled = [
      for (final Pair pair in shownPoints)
        Pair(pair.x, pair.y * factor, dateTime: pair.dateTime),
    ];
    return _ScaledGraphPoints(
      points: scaled,
      totalBefore: shownTotal * factor,
    );
  }

  Widget _wrapWithBuilder(BuildContext context, Widget child) {
    return widget.builder != null ? widget.builder!(child) : child;
  }

  Widget _buildChartWidget(
    BuildContext context, {
    required _PastSpendingGraphSnapshot snapshot,
    required List<Pair> points,
    required double totalBefore,
    required bool visible,
  }) {
    final Widget chart = LineChartWrapper(
      points: [points],
      isCurved: true,
      extraLeftPaddingIfSmall: widget.extraLeftPaddingIfSmall,
      amountBefore: totalBefore,
      endDate: snapshot.endDate,
      dataIdentity: snapshot.chartIdentity,
      placeholder: !visible,
    );
    final Widget content = Stack(
      alignment: AlignmentDirectional.topStart,
      children: [
        Visibility(
          key: const ValueKey('past-spending-graph-chart'),
          visible: visible,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          maintainSemantics: false,
          child: TickerMode(enabled: visible, child: chart),
        ),
        if (!visible)
          const _GraphGeometryPlaceholder(
            key: ValueKey('past-spending-graph-placeholder'),
          ),
      ],
    );
    return _wrapWithBuilder(context, content);
  }

  Widget _buildLineChartStreams(
    BuildContext context,
    AllWallets allWallets, {
    DateTime? earliestTransactionDate,
    DateTime? latestTransactionDate,
    bool suspended = false,
  }) {
    final _PastSpendingGraphSnapshot snapshot = _buildGraphSnapshot(
      allWallets,
      earliestTransactionDate: earliestTransactionDate,
      latestTransactionDate: latestTransactionDate,
    );
    if (!suspended) {
      _ensureStreams(snapshot);
    }

    return StreamBuilder<double?>(
      stream: totalBeforeStream,
      builder: (context, snapshotTotalSpentBefore) {
        return StreamBuilder<List<Transaction>>(
          stream: transactionsStream,
          builder: (context, transactionsSnapshot) {
            final bool totalFresh = !suspended &&
                _isFreshStreamSnapshot(snapshotTotalSpentBefore) &&
                snapshotTotalSpentBefore.data != null;
            final bool transactionsFresh = !suspended &&
                _isFreshStreamSnapshot(transactionsSnapshot) &&
                transactionsSnapshot.data != null;
            final double? totalBefore = totalFresh
                ? (snapshot.ignorePastAmountSpent
                    ? 0.0
                    : snapshotTotalSpentBefore.data!)
                : null;

            if (totalFresh && transactionsFresh && totalBefore != null) {
              final List<Transaction> transactions = transactionsSnapshot.data!;
              final bool sameRequest =
                  _lastPointsRequestKey == snapshot.pointsKey &&
                      _lastPointsRequestTotalBefore == totalBefore &&
                      identical(
                        transactions,
                        _lastPointsRequestTransactions,
                      );
              if (!sameRequest) {
                _lastPointsRequestKey = snapshot.pointsKey;
                _lastPointsRequestTotalBefore = totalBefore;
                _lastPointsRequestTransactions = transactions;
                final int requestId = ++_pointsGeneration;
                final CalculatePointsParams params = CalculatePointsParams(
                  transactions: transactions,
                  customStartDate: snapshot.startDate,
                  customEndDate: snapshot.endDate,
                  totalSpentBefore: totalBefore,
                  isIncome: snapshot.isIncome,
                  allWallets: snapshot.allWallets,
                  showCumulativeSpending: snapshot.showCumulativeSpending,
                  appStateSettingsPassed: snapshot.pointsSettingsPassed,
                );
                pointsFuture = calculatePointsForDisplay(
                  params,
                  allowSync: !snapshot.allTimeUpToFirstTransaction,
                ).then((List<Pair> points) {
                  if (_pointsGeneration != requestId) {
                    // Drop a completion superseded by a newer request. The
                    // FutureBuilder also ignores stale futures by identity.
                    return points;
                  }
                  return points;
                });
              }
            }

            return FutureBuilder<List<Pair>>(
              future: pointsFuture,
              builder: (context, snapshotPoints) {
                final bool pointsReady = !suspended &&
                    totalFresh &&
                    transactionsFresh &&
                    _lastPointsRequestKey == snapshot.pointsKey &&
                    snapshotPoints.connectionState == ConnectionState.done &&
                    snapshotPoints.hasData;
                if (pointsReady) {
                  final List<Pair> points =
                      snapshotPoints.data ?? const <Pair>[];
                  if (points.length <= 1 && widget.hideIfOnlyOneEntry == true) {
                    return SizedBox.shrink();
                  }
                  final double shownTotal = totalBefore!;
                  _shownPoints = points;
                  _shownTotalBefore = shownTotal;
                  _shownSnapshot = snapshot;
                  _hasShownChart = true;
                  return _buildChartWidget(
                    context,
                    snapshot: snapshot,
                    points: points,
                    totalBefore: shownTotal,
                    visible: true,
                  );
                }

                if (!suspended) {
                  final _ScaledGraphPoints? scaled =
                      _scaleShownPointsIfPureCurrencyChange(snapshot);
                  if (scaled != null) {
                    return _buildChartWidget(
                      context,
                      snapshot: snapshot,
                      points: scaled.points,
                      totalBefore: scaled.totalBefore,
                      visible: true,
                    );
                  }
                }

                if (_hasShownChart) {
                  // Keep the chart state mounted (preserving reveal state and
                  // fixed geometry) without rendering a transient placeholder
                  // series that would tween into the real data when it arrives.
                  return _buildChartWidget(
                    context,
                    snapshot: snapshot,
                    points: const [],
                    totalBefore: 0,
                    visible: false,
                  );
                }
                return _wrapWithBuilder(
                  context,
                  const _GraphGeometryPlaceholder(),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildWithAllWallets(BuildContext context, AllWallets allWallets) {
    if (widget.allTimeUpToFirstTransaction) {
      _syncEarliestStream();
      return StreamBuilder<EarliestLatestDateTime?>(
        stream: earliestLatestStream,
        builder: (context, snapshot) {
          final bool connected =
              snapshot.connectionState == ConnectionState.active ||
                  snapshot.connectionState == ConnectionState.done;
          bool suspended = false;
          if (connected) {
            _earliestData = snapshot.data;
            if (snapshot.data == null) {
              return SizedBox.shrink();
            }
          } else {
            if (_earliestData == null) {
              return SizedBox.shrink();
            }
            suspended = true;
          }
          final EarliestLatestDateTime data = _earliestData!;
          return _buildLineChartStreams(
            context,
            allWallets,
            earliestTransactionDate: data.earliest,
            latestTransactionDate: data.latest,
            suspended: suspended,
          );
        },
      );
    }
    if (_earliestSnapshot != null || earliestLatestStream != null) {
      _earliestSnapshot = null;
      earliestLatestStream = null;
      _earliestGeneration++;
      _earliestData = null;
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
