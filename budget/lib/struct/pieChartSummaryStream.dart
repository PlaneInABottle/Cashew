import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/periodCyclePicker.dart';
import 'package:flutter/material.dart';

/// Captures everything that changes the result stream of a pie chart summary.
///
/// Widget rebuilds that leave these inputs unchanged can reuse the existing
/// database watch stream instead of cancelling and re-subscribing it.
class PieChartSummaryStreamKey {
  const PieChartSummaryStreamKey._({
    required this.databaseRef,
    required this.allWallets,
    required this.walletsSignature,
    required this.walletPks,
    required this.isIncome,
    required this.followCustomPeriodCycle,
    required this.cycleSettingsExtension,
    required this.forcedDateTimeRange,
    required this.periodStart,
    required this.periodEnd,
    required this.searchFilters,
    required this.searchFiltersSignature,
    required this.settingsSignature,
  });

  factory PieChartSummaryStreamKey.build({
    required AllWallets allWallets,
    required List<String>? walletPks,
    required bool? isIncome,
    required bool followCustomPeriodCycle,
    required String cycleSettingsExtension,
    required DateTimeRange? forcedDateTimeRange,
    required SearchFilters? searchFilters,
  }) {
    final String settingsSignature = jsonEncode([
      for (final String key in <String>[
        'selectedWalletPk',
        'cachedCurrencyExchange',
        'customCurrencyAmounts',
      ])
        appStateSettings[key]?.toString(),
      for (final String suffix in <String>[
        'selectedPeriodCycleType',
        'cycleStartDate',
        'cyclePeriodLength',
        'cycleReoccurrence',
        'customPeriodPastDays',
        'customPeriodStartDate',
        'customPeriodEndDate',
      ])
        appStateSettings['$suffix$cycleSettingsExtension']?.toString(),
    ]);

    DateTime? periodStart;
    DateTime? periodEnd;
    if (forcedDateTimeRange != null) {
      periodStart = forcedDateTimeRange.start;
      periodEnd = forcedDateTimeRange.end;
    } else if (followCustomPeriodCycle) {
      periodStart = getStartDateOfSelectedCustomPeriod(cycleSettingsExtension);
      periodEnd = getEndDateOfSelectedCustomPeriod(cycleSettingsExtension);
    }

    return PieChartSummaryStreamKey._(
      databaseRef: database,
      allWallets: allWallets,
      walletsSignature: jsonEncode([
        for (final TransactionWallet wallet in allWallets.list)
          [wallet.walletPk, wallet.currency],
      ]),
      walletPks:
          walletPks == null ? null : List<String>.unmodifiable(walletPks),
      isIncome: isIncome,
      followCustomPeriodCycle: followCustomPeriodCycle,
      cycleSettingsExtension: cycleSettingsExtension,
      forcedDateTimeRange: forcedDateTimeRange,
      periodStart: periodStart,
      periodEnd: periodEnd,
      searchFilters: searchFilters,
      searchFiltersSignature: _searchFiltersSignature(searchFilters),
      settingsSignature: settingsSignature,
    );
  }

  final FinanceDatabase databaseRef;
  final AllWallets allWallets;
  final String walletsSignature;
  final List<String>? walletPks;
  final bool? isIncome;
  final bool followCustomPeriodCycle;
  final String cycleSettingsExtension;
  final DateTimeRange? forcedDateTimeRange;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final SearchFilters? searchFilters;
  final String searchFiltersSignature;
  final String settingsSignature;

  Stream<List<CategoryWithTotal>> createStream() {
    return databaseRef.watchTotalSpentInEachCategoryInTimeRangeFromCategories(
      allWallets: allWallets,
      start: DateTime.now(),
      end: DateTime.now(),
      categoryFks: null,
      categoryFksExclude: null,
      budgetTransactionFilters: null,
      memberTransactionFilters: null,
      allTime: true,
      walletPks: walletPks,
      isIncome: isIncome,
      followCustomPeriodCycle: followCustomPeriodCycle,
      cycleSettingsExtension: cycleSettingsExtension,
      forcedDateTimeRange: forcedDateTimeRange,
      countUnassignedTransactions: true,
      includeAllSubCategories: true,
      searchFilters: searchFilters,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PieChartSummaryStreamKey &&
        identical(databaseRef, other.databaseRef) &&
        walletsSignature == other.walletsSignature &&
        _stringListEquals(walletPks, other.walletPks) &&
        isIncome == other.isIncome &&
        followCustomPeriodCycle == other.followCustomPeriodCycle &&
        cycleSettingsExtension == other.cycleSettingsExtension &&
        _dateTimeEquals(
            forcedDateTimeRange?.start, other.forcedDateTimeRange?.start) &&
        _dateTimeEquals(
            forcedDateTimeRange?.end, other.forcedDateTimeRange?.end) &&
        _dateTimeEquals(periodStart, other.periodStart) &&
        _dateTimeEquals(periodEnd, other.periodEnd) &&
        searchFiltersSignature == other.searchFiltersSignature &&
        settingsSignature == other.settingsSignature;
  }

  @override
  int get hashCode => Object.hash(
        databaseRef,
        walletsSignature,
        walletPks == null ? null : Object.hashAll(walletPks!),
        isIncome,
        followCustomPeriodCycle,
        cycleSettingsExtension,
        forcedDateTimeRange?.start.microsecondsSinceEpoch,
        forcedDateTimeRange?.end.microsecondsSinceEpoch,
        periodStart?.microsecondsSinceEpoch,
        periodEnd?.microsecondsSinceEpoch,
        searchFiltersSignature,
        settingsSignature,
      );
}

bool _dateTimeEquals(DateTime? a, DateTime? b) {
  if (a == null || b == null) return a == b;
  return a.microsecondsSinceEpoch == b.microsecondsSinceEpoch &&
      a.isUtc == b.isUtc;
}

bool _stringListEquals(List<String>? a, List<String>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _searchFiltersSignature(SearchFilters? filters) {
  if (filters == null) return 'null';
  String? dateTime(DateTime? value) => value?.microsecondsSinceEpoch.toString();
  String? range(DateTimeRange? value) =>
      value == null ? null : '${dateTime(value.start)}:${dateTime(value.end)}';
  return jsonEncode({
    'walletPks': filters.walletPks,
    'categoryPks': filters.categoryPks,
    'subcategoryPks': filters.subcategoryPks,
    'budgetPks': filters.budgetPks,
    'excludedBudgetPks': filters.excludedBudgetPks,
    'objectivePks': filters.objectivePks,
    'objectiveLoanPks': filters.objectiveLoanPks,
    'expenseIncome': [for (final item in filters.expenseIncome) item.index],
    'positiveCashFlow': filters.positiveCashFlow,
    'paidStatus': [for (final item in filters.paidStatus) item.index],
    'transactionTypes': [
      for (final item in filters.transactionTypes) item?.index
    ],
    'budgetTransactionFilters': [
      for (final item in filters.budgetTransactionFilters) item.index
    ],
    'methodAdded': [for (final item in filters.methodAdded) item?.index],
    'amountRange': filters.amountRange == null
        ? null
        : [filters.amountRange!.start, filters.amountRange!.end],
    'dateTimeRange': range(filters.dateTimeRange),
    'searchQuery': filters.searchQuery,
    'titleContains': filters.titleContains,
    'noteContains': filters.noteContains,
  });
}
