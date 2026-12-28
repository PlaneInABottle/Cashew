import 'package:budget/database/tables.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _expectBudgetScenario(
  FinanceDatabase db,
  AllWallets allWallets, {
  required DateTime start,
  required DateTime end,
  required double expectedTotal,
  required Map<String, double> expectedCategoryTotals,
  required List<String> expectedCategoryOrder,
  Budget? budget,
  List<String>? categoryFks,
  List<String>? categoryFksExclude,
  List<BudgetTransactionFilters>? budgetTransactionFilters,
  List<String>? memberTransactionFilters,
  String? member,
  String? onlyShowTransactionsBelongingToBudgetPk,
  bool allTime = false,
  List<String>? walletPks,
  bool? isIncome,
  bool paidOnly = true,
  SearchFilters? searchFilters,
}) async {
  final total = await db.watchTotalOfBudget(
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
    searchFilters: searchFilters,
    paidOnly: paidOnly,
  ).first;
  final byCategory = await db
      .watchTotalSpentInEachCategoryInTimeRangeFromCategories(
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
    searchFilters: searchFilters,
    paidOnly: paidOnly,
  ).first;

  expect(total, isNotNull);
  expect(total, closeTo(expectedTotal, 1e-9));
  expect(
    byCategory.map((entry) => entry.category.categoryPk).toList(),
    expectedCategoryOrder,
  );
  expect(
    byCategory.map((entry) => entry.category.categoryPk).toSet(),
    expectedCategoryTotals.keys.toSet(),
  );
  for (final entry in byCategory) {
    expect(
      entry.total,
      closeTo(expectedCategoryTotals[entry.category.categoryPk]!, 1e-9),
      reason: 'category ${entry.category.categoryPk} total',
    );
  }
  expect(
    byCategory.fold<double>(0, (sum, entry) => sum + entry.total),
    closeTo(total!, 1e-9),
  );
}

void main() {
  test('budget total and per-category total queries filter identically',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    try {
      final dateCreated = DateTime(2025, 12, 1);
      await db.into(db.wallets).insert(TransactionWallet(
            walletPk: 'wallet-usd',
            name: 'USD',
            dateCreated: dateCreated,
            order: 0,
            currency: 'usd',
            decimals: 2,
          ));
      await db.into(db.wallets).insert(TransactionWallet(
            walletPk: 'wallet-eur',
            name: 'EUR',
            dateCreated: dateCreated,
            order: 1,
            currency: 'eur',
            decimals: 2,
          ));
      await db.into(db.wallets).insert(TransactionWallet(
            walletPk: 'wallet-try',
            name: 'TRY',
            dateCreated: dateCreated,
            order: 2,
            currency: 'try',
            decimals: 2,
          ));
      for (final category in [
        ('0', 'Balance correction', 0),
        ('cat-food', 'Food', 1),
        ('cat-rent', 'Rent', 2),
        ('cat-salary', 'Salary', 3),
        ('cat-travel', 'Travel', 4),
      ]) {
        await db.into(db.categories).insert(TransactionCategory(
              categoryPk: category.$1,
              name: category.$2,
              dateCreated: dateCreated,
              order: category.$3,
              income: false,
            ));
      }
      final budget = Budget(
        budgetPk: 'budget-1',
        name: 'Monthly',
        amount: 500,
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 1, 31),
        income: false,
        archived: false,
        addedTransactionsOnly: false,
        periodLength: 30,
        dateCreated: dateCreated,
        pinned: false,
        order: 0,
        walletFk: 'wallet-usd',
        isAbsoluteSpendingLimit: false,
      );
      await db.into(db.budgets).insert(budget);

      Future<void> addTransaction(
        String pk,
        double amount,
        String categoryFk,
        String walletFk,
        DateTime dateCreated, {
        bool income = false,
        bool paid = true,
        String ownerEmail = 'alice@example.com',
        List<String>? budgetFksExclude,
        String? sharedReferenceBudgetPk,
      }) async {
        await db.into(db.transactions).insert(Transaction(
              transactionPk: pk,
              name: pk,
              amount: amount,
              note: '',
              categoryFk: categoryFk,
              walletFk: walletFk,
              dateCreated: dateCreated,
              income: income,
              paid: paid,
              skipPaid: false,
              transactionOwnerEmail: ownerEmail,
              budgetFksExclude: budgetFksExclude,
              sharedReferenceBudgetPk: sharedReferenceBudgetPk,
            ));
      }

      await addTransaction('food-usd-paid', -50, 'cat-food', 'wallet-usd',
          DateTime(2026, 1, 10));
      await addTransaction('food-eur-paid', -20, 'cat-food', 'wallet-eur',
          DateTime(2026, 1, 11));
      await addTransaction('food-usd-unpaid', -30, 'cat-food', 'wallet-usd',
          DateTime(2026, 1, 12),
          paid: false);
      await addTransaction('rent-try-paid', -400, 'cat-rent', 'wallet-try',
          DateTime(2026, 1, 13));
      await addTransaction('salary-usd-paid', 200, 'cat-salary', 'wallet-usd',
          DateTime(2026, 1, 14),
          income: true);
      await addTransaction('correction-usd-paid', 100, '0', 'wallet-usd',
          DateTime(2026, 1, 15));
      await addTransaction('travel-usd-paid', -25, 'cat-travel', 'wallet-usd',
          DateTime(2026, 1, 16));
      await addTransaction('food-outside-range', -99, 'cat-food', 'wallet-usd',
          DateTime(2026, 2, 15));
      await addTransaction('food-bob-paid', -15, 'cat-food', 'wallet-usd',
          DateTime(2026, 1, 17),
          ownerEmail: 'bob@example.com');
      await addTransaction('food-excluded-budget', -11, 'cat-food',
          'wallet-usd', DateTime(2026, 1, 18),
          budgetFksExclude: ['budget-1']);
      await addTransaction('food-budget-member', -7, 'cat-food', 'wallet-usd',
          DateTime(2026, 1, 19),
          sharedReferenceBudgetPk: 'budget-1');

      final wallets = await db.select(db.wallets).get();
      final allWallets = AllWallets(
        list: wallets,
        indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
      );
      appStateSettings = {
        'selectedWalletPk': 'wallet-usd',
        'cachedCurrencyExchange': {'usd': 1, 'eur': 2, 'try': 40},
      };
      final start = DateTime(2026, 1, 1);
      final end = DateTime(2026, 1, 31);

      // Default budget filters exclude income and balance corrections, while
      // category filters, member filters and the budget exclusion list apply.
      await _expectBudgetScenario(
        db,
        allWallets,
        start: start,
        end: end,
        budget: budget,
        budgetTransactionFilters: [
          BudgetTransactionFilters.defaultBudgetTransactionFilters
        ],
        member: 'alice@example.com',
        categoryFks: ['cat-food', 'cat-rent', 'cat-salary', 'cat-travel', '0'],
        categoryFksExclude: ['cat-travel'],
        expectedTotal: -77,
        expectedCategoryTotals: {'cat-food': -67, 'cat-rent': -10},
        expectedCategoryOrder: ['cat-food', 'cat-rent'],
      );

      // Unpaid, income and correction rows participate without a budget or
      // budget filters, and ordering follows absolute totals across wallets.
      await _expectBudgetScenario(
        db,
        allWallets,
        start: start,
        end: end,
        categoryFksExclude: ['cat-travel'],
        paidOnly: false,
        expectedTotal: 167,
        expectedCategoryTotals: {
          'cat-salary': 200,
          'cat-food': -123,
          '0': 100,
          'cat-rent': -10,
        },
        expectedCategoryOrder: ['cat-salary', 'cat-food', '0', 'cat-rent'],
      );

      // An include list alone (with an empty exclude list normalized to null)
      // remains an inclusion filter.
      await _expectBudgetScenario(
        db,
        allWallets,
        start: start,
        end: end,
        categoryFks: ['cat-food', 'cat-rent'],
        categoryFksExclude: [],
        expectedTotal: -103,
        expectedCategoryTotals: {'cat-food': -93, 'cat-rent': -10},
        expectedCategoryOrder: ['cat-food', 'cat-rent'],
      );

      // isIncome != null excludes the balance correction category, and the
      // budget membership and exclusion predicates narrow to one row.
      await _expectBudgetScenario(
        db,
        allWallets,
        start: start,
        end: end,
        budget: budget,
        isIncome: false,
        onlyShowTransactionsBelongingToBudgetPk: 'budget-1',
        expectedTotal: -7,
        expectedCategoryTotals: {'cat-food': -7},
        expectedCategoryOrder: ['cat-food'],
      );

      // Search filters use the same transaction predicate in both queries.
      await _expectBudgetScenario(
        db,
        allWallets,
        start: start,
        end: end,
        searchFilters: SearchFilters(
          walletPks: ['wallet-eur', 'wallet-usd'],
          positiveCashFlow: false,
        ),
        expectedTotal: -18,
        expectedCategoryTotals: {
          '0': 100,
          'cat-food': -93,
          'cat-travel': -25,
        },
        expectedCategoryOrder: ['0', 'cat-food', 'cat-travel'],
      );
    } finally {
      await db.close();
    }
  });
}
