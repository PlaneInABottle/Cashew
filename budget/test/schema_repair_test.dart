import 'dart:io';

import 'package:budget/database/schema_repair.dart';
import 'package:budget/database/schema_versions.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart' as database_global;
import 'package:budget/struct/syncClient.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _officialDdl = r'''
CREATE TABLE IF NOT EXISTS "wallets" ("wallet_pk" TEXT NOT NULL, "name" TEXT NOT NULL, "colour" TEXT NULL, "icon_name" TEXT NULL, "date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "order" INTEGER NOT NULL, "currency" TEXT NULL, "currency_format" TEXT NULL, "decimals" INTEGER NOT NULL DEFAULT 2, "home_page_widget_display" TEXT NULL DEFAULT NULL, "archived" INTEGER NOT NULL DEFAULT (0) CHECK ("archived" IN (0, 1)), "emoji_icon_name" TEXT NULL, PRIMARY KEY ("wallet_pk"));
CREATE TABLE IF NOT EXISTS "categories" ("category_pk" TEXT NOT NULL, "name" TEXT NOT NULL, "colour" TEXT NULL, "icon_name" TEXT NULL, "emoji_icon_name" TEXT NULL, "date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "order" INTEGER NOT NULL, "income" INTEGER NOT NULL DEFAULT 0 CHECK ("income" IN (0, 1)), "method_added" INTEGER NULL, "main_category_pk" TEXT NULL DEFAULT NULL REFERENCES categories (category_pk), "archived" INTEGER NOT NULL DEFAULT (0) CHECK ("archived" IN (0, 1)), PRIMARY KEY ("category_pk"));
CREATE TABLE IF NOT EXISTS "objectives" ("objective_pk" TEXT NOT NULL, "type" INTEGER NOT NULL DEFAULT 0, "name" TEXT NOT NULL, "amount" REAL NOT NULL, "order" INTEGER NOT NULL, "colour" TEXT NULL, "date_created" INTEGER NOT NULL, "end_date" INTEGER NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "icon_name" TEXT NULL, "emoji_icon_name" TEXT NULL, "income" INTEGER NOT NULL DEFAULT 0 CHECK ("income" IN (0, 1)), "pinned" INTEGER NOT NULL DEFAULT 1 CHECK ("pinned" IN (0, 1)), "archived" INTEGER NOT NULL DEFAULT 0 CHECK ("archived" IN (0, 1)), "wallet_fk" TEXT NOT NULL DEFAULT '0' REFERENCES wallets (wallet_pk), PRIMARY KEY ("objective_pk"));
CREATE TABLE IF NOT EXISTS "transactions" ("transaction_pk" TEXT NOT NULL, "paired_transaction_fk" TEXT NULL DEFAULT NULL REFERENCES transactions (transaction_pk), "name" TEXT NOT NULL, "amount" REAL NOT NULL, "note" TEXT NOT NULL, "category_fk" TEXT NOT NULL REFERENCES categories (category_pk), "sub_category_fk" TEXT NULL DEFAULT NULL REFERENCES categories (category_pk), "wallet_fk" TEXT NOT NULL DEFAULT '0' REFERENCES wallets (wallet_pk), "date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "original_date_due" INTEGER NULL DEFAULT 1761204128, "income" INTEGER NOT NULL DEFAULT 0 CHECK ("income" IN (0, 1)), "period_length" INTEGER NULL, "reoccurrence" INTEGER NULL, "end_date" INTEGER NULL, "upcoming_transaction_notification" INTEGER NULL DEFAULT 1 CHECK ("upcoming_transaction_notification" IN (0, 1)), "type" INTEGER NULL, "paid" INTEGER NOT NULL DEFAULT 0 CHECK ("paid" IN (0, 1)), "created_another_future_transaction" INTEGER NULL DEFAULT 0 CHECK ("created_another_future_transaction" IN (0, 1)), "skip_paid" INTEGER NOT NULL DEFAULT 0 CHECK ("skip_paid" IN (0, 1)), "method_added" INTEGER NULL, "transaction_owner_email" TEXT NULL, "transaction_original_owner_email" TEXT NULL, "shared_key" TEXT NULL, "shared_old_key" TEXT NULL, "shared_status" INTEGER NULL, "shared_date_updated" INTEGER NULL, "shared_reference_budget_pk" TEXT NULL, "objective_fk" TEXT NULL REFERENCES objectives (objective_pk), "objective_loan_fk" TEXT NULL REFERENCES objectives (objective_pk), "budget_fks_exclude" TEXT NULL, PRIMARY KEY ("transaction_pk"));
CREATE TABLE IF NOT EXISTS "budgets" ("budget_pk" TEXT NOT NULL, "name" TEXT NOT NULL, "amount" REAL NOT NULL, "colour" TEXT NULL, "start_date" INTEGER NOT NULL, "end_date" INTEGER NOT NULL, "wallet_fks" TEXT NULL, "category_fks" TEXT NULL, "category_fks_exclude" TEXT NULL, "income" INTEGER NOT NULL DEFAULT 0 CHECK ("income" IN (0, 1)), "archived" INTEGER NOT NULL DEFAULT 0 CHECK ("archived" IN (0, 1)), "added_transactions_only" INTEGER NOT NULL DEFAULT 0 CHECK ("added_transactions_only" IN (0, 1)), "period_length" INTEGER NOT NULL, "reoccurrence" INTEGER NULL, "date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "pinned" INTEGER NOT NULL DEFAULT 0 CHECK ("pinned" IN (0, 1)), "order" INTEGER NOT NULL, "wallet_fk" TEXT NOT NULL DEFAULT '0' REFERENCES wallets (wallet_pk), "budget_transaction_filters" TEXT NULL DEFAULT NULL, "member_transaction_filters" TEXT NULL DEFAULT NULL, "shared_key" TEXT NULL, "shared_owner_member" INTEGER NULL, "shared_date_updated" INTEGER NULL, "shared_members" TEXT NULL, "shared_all_members_ever" TEXT NULL, "is_absolute_spending_limit" INTEGER NOT NULL DEFAULT 0 CHECK ("is_absolute_spending_limit" IN (0, 1)), PRIMARY KEY ("budget_pk"));
CREATE TABLE IF NOT EXISTS "category_budget_limits" ("category_limit_pk" TEXT NOT NULL, "category_fk" TEXT NOT NULL REFERENCES categories (category_pk), "budget_fk" TEXT NOT NULL REFERENCES budgets (budget_pk), "amount" REAL NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "wallet_fk" TEXT NOT NULL DEFAULT '0' REFERENCES wallets (wallet_pk), PRIMARY KEY ("category_limit_pk"));
CREATE TABLE IF NOT EXISTS "associated_titles" ("associated_title_pk" TEXT NOT NULL, "category_fk" TEXT NOT NULL REFERENCES categories (category_pk), "title" TEXT NOT NULL, "date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "order" INTEGER NOT NULL, "is_exact_match" INTEGER NOT NULL DEFAULT 0 CHECK ("is_exact_match" IN (0, 1)), "archived" INTEGER NOT NULL DEFAULT (0) CHECK ("archived" IN (0, 1)), PRIMARY KEY ("associated_title_pk"));
CREATE TABLE IF NOT EXISTS "app_settings" ("settings_pk" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "settings_j_s_o_n" TEXT NOT NULL, "date_updated" INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS "scanner_templates" ("scanner_template_pk" TEXT NOT NULL, "date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL DEFAULT 1761204128, "template_name" TEXT NOT NULL, "contains" TEXT NOT NULL, "title_transaction_before" TEXT NOT NULL, "title_transaction_after" TEXT NOT NULL, "amount_transaction_before" TEXT NOT NULL, "amount_transaction_after" TEXT NOT NULL, "default_category_fk" TEXT NOT NULL REFERENCES categories (category_pk), "wallet_fk" TEXT NOT NULL DEFAULT '0' REFERENCES wallets (wallet_pk), "ignore" INTEGER NOT NULL DEFAULT 0 CHECK ("ignore" IN (0, 1)), "default_title" TEXT NULL DEFAULT (NULL), PRIMARY KEY ("scanner_template_pk"));
CREATE TABLE IF NOT EXISTS "delete_logs" ("delete_log_pk" TEXT NOT NULL, "entry_pk" TEXT NOT NULL, "type" INTEGER NOT NULL, "date_time_modified" INTEGER NOT NULL DEFAULT 1761204128, PRIMARY KEY ("delete_log_pk"));
CREATE TABLE IF NOT EXISTS "tags" ("date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL, "order" INTEGER NOT NULL, "archived" INTEGER NOT NULL DEFAULT 0 CHECK ("archived" IN (0, 1)), "name" TEXT NOT NULL, "colour" TEXT NULL, "icon_name" TEXT NULL, "emoji_icon_name" TEXT NULL, "tag_pk" TEXT NOT NULL, PRIMARY KEY ("tag_pk"));
CREATE TABLE IF NOT EXISTS "transaction_to_tag_links" ("transaction_pk" TEXT NULL REFERENCES transactions (transaction_pk), "tag_pk" TEXT NULL REFERENCES tags (tag_pk), PRIMARY KEY ("transaction_pk", "tag_pk"));
''';

class _RawSchemaDatabase extends GeneratedDatabase {
  _RawSchemaDatabase(QueryExecutor executor, this.version) : super(executor);

  final int version;

  @override
  int get schemaVersion => version;

  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
      );
}

class _Schema47Database extends GeneratedDatabase {
  _Schema47Database(QueryExecutor executor) : super(executor);

  @override
  int get schemaVersion => 47;

  late final Iterable<DatabaseSchemaEntity> _entities =
      Schema47(database: this).entities;

  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => _entities;

  @override
  Iterable<TableInfo> get allTables => allSchemaEntities.whereType<TableInfo>();

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async => m.createAll(),
      );
}

Future<void> _executeDdl(GeneratedDatabase db) async {
  for (final statement in _officialDdl.split(';')) {
    final trimmed = statement.trim();
    if (trimmed.isNotEmpty) {
      await db.customStatement(trimmed);
    }
  }
}

Future<void> _seedOfficialData(GeneratedDatabase db) async {
  const timestamp = 1766880000;
  await db.customStatement(
      "INSERT INTO app_settings (settings_pk, settings_j_s_o_n, date_updated) "
      "VALUES (0, '{}', $timestamp)");
  await db.customStatement(
      "INSERT INTO wallets (wallet_pk, name, date_created, \"order\", currency, archived, emoji_icon_name) VALUES "
      "('wallet-usd', 'USD Wallet', $timestamp, 0, 'usd', 1, '💵'), "
      "('wallet-eur', 'EUR Wallet', $timestamp, 1, 'eur', 0, NULL)");
  await db.customStatement(
      "INSERT INTO categories (category_pk, name, date_created, \"order\", archived) VALUES "
      "('cat-food', 'Food', $timestamp, 0, 1), "
      "('cat-travel', 'Travel', $timestamp, 1, 0)");
  await db.customStatement(
      "INSERT INTO transactions (transaction_pk, name, amount, note, category_fk, wallet_fk, date_created, paid) VALUES "
      "('tx-1', 'Lunch', -12.50, 'lunch note', 'cat-food', 'wallet-usd', $timestamp, 1), "
      "('tx-2', 'Train', -20.0, 'travel note', 'cat-travel', 'wallet-eur', $timestamp + 3600, 1)");
  await db.customStatement(
      "INSERT INTO objectives (objective_pk, name, amount, \"order\", date_created, wallet_fk) VALUES "
      "('obj-1', 'Trip', 100, 0, $timestamp, 'wallet-usd')");
  await db.customStatement(
      "INSERT INTO budgets (budget_pk, name, amount, start_date, end_date, period_length, date_created, \"order\", wallet_fk) VALUES "
      "('budget-1', 'Monthly', 500, $timestamp, $timestamp + 86400, 30, $timestamp, 0, 'wallet-usd')");
  await db.customStatement(
      "INSERT INTO category_budget_limits (category_limit_pk, category_fk, budget_fk, amount, wallet_fk) VALUES "
      "('limit-1', 'cat-food', 'budget-1', 100, 'wallet-usd')");
  await db.customStatement(
      "INSERT INTO associated_titles (associated_title_pk, category_fk, title, date_created, \"order\", archived) VALUES "
      "('title-1', 'cat-food', 'Rent', $timestamp, 0, 1)");
  await db.customStatement(
      "INSERT INTO scanner_templates (scanner_template_pk, date_created, template_name, contains, title_transaction_before, title_transaction_after, amount_transaction_before, amount_transaction_after, default_category_fk, wallet_fk, default_title) VALUES "
      "('scanner-1', $timestamp, 'Receipt', 'x', '', '', '', '', 'cat-food', 'wallet-usd', 'Auto Title')");
  await db.customStatement(
      "INSERT INTO delete_logs (delete_log_pk, entry_pk, type) VALUES "
      "('delete-1', 'old-entry', 0)");
  await db.customStatement(
      "INSERT INTO tags (date_created, \"order\", archived, name, emoji_icon_name, tag_pk) VALUES "
      "($timestamp, 0, 1, 'Trip', '✈️', 'tag-1')");
  await db.customStatement(
      "INSERT INTO transaction_to_tag_links (transaction_pk, tag_pk) VALUES "
      "('tx-1', 'tag-1')");
}

Future<void> _createOfficialDatabase(File file, int version) async {
  final db = _RawSchemaDatabase(NativeDatabase(file), version);
  try {
    await _executeDdl(db);
    await _seedOfficialData(db);
  } finally {
    await db.close();
  }
}

Future<void> _createForkV47Database(File file) async {
  final db = _Schema47Database(NativeDatabase(file));
  try {
    const timestamp = 1766880000;
    await db.customStatement(
        "INSERT INTO wallets (wallet_pk, name, date_created, \"order\", currency) VALUES "
        "('wallet-usd', 'USD Wallet', $timestamp, 0, 'usd')");
    await db.customStatement(
        "INSERT INTO categories (category_pk, name, date_created, \"order\") VALUES "
        "('cat-food', 'Food', $timestamp, 0)");
    await db.customStatement(
        "INSERT INTO transactions (transaction_pk, name, amount, note, category_fk, wallet_fk, date_created, paid, foreign_amount, foreign_currency, exchange_wallet_currency, exchange_quote_amount, exchange_rate, exchange_rate_captured_at, exchange_rate_date, exchange_confirmed_at) VALUES "
        "('tx-fx', 'Hotel', -21.80, 'fx', 'cat-food', 'wallet-usd', $timestamp, 1, 20, 'eur', 'usd', 21.80, 1.09, $timestamp, '2026-12-25', NULL)");
    await db.customStatement(
        "INSERT INTO associated_titles (associated_title_pk, category_fk, title, date_created, \"order\") VALUES "
        "('title-1', 'cat-food', 'Hotel', $timestamp, 0)");
    await db.customStatement(
        "INSERT INTO scanner_templates (scanner_template_pk, date_created, template_name, contains, title_transaction_before, title_transaction_after, amount_transaction_before, amount_transaction_after, default_category_fk) VALUES "
        "('scanner-1', $timestamp, 'Receipt', 'x', '', '', '', '', 'cat-food')");
  } finally {
    await db.close();
  }
}

Future<Map<String, Object?>> _rawSnapshot(File file, int version) async {
  final db = _RawSchemaDatabase(NativeDatabase(file), version);
  try {
    final versionRow =
        (await db.customSelect('PRAGMA user_version').getSingle()).data;
    final tables = (await db
            .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
            .get())
        .map((row) => row.data['name'] as String)
        .toSet();
    final transactionColumns = (await db
            .customSelect('PRAGMA table_info("transactions")')
            .get())
        .map((row) => row.data['name'] as String)
        .toSet();
    return {
      'user_version': versionRow['user_version'],
      'tables': tables,
      'transaction_columns': transactionColumns,
    };
  } finally {
    await db.close();
  }
}

Future<Map<String, Object?>> _hiddenValues(
    FinanceDatabase db, String table, String pkColumn, String pk) async {
  final columns = {
    'wallets': ['archived', 'emoji_icon_name'],
    'categories': ['archived'],
    'associated_titles': ['archived'],
    'scanner_templates': ['default_title'],
  }[table]!;
  final row = await db
      .customSelect(
          'SELECT ${columns.join(', ')} FROM $table WHERE $pkColumn = ?',
          variables: [Variable<String>(pk)])
      .getSingle();
  return Map<String, Object?>.from(row.data);
}

Future<List<String>> _fxColumns(FinanceDatabase db) async {
  final rows = await db.customSelect('PRAGMA table_info("transactions")').get();
  return rows
      .map((row) => row.data['name'] as String)
      .where((name) => foreignExpenseColumnDefinitions.containsKey(name))
      .toList()
    ..sort();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cashew-schema-repair-');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('creates a fresh v50 database with official additions and FX',
      () async {
    final file = File('${tempDir.path}/fresh-v50.sqlite');
    final db = FinanceDatabase(NativeDatabase(file));
    try {
      final version =
          (await db.customSelect('PRAGMA user_version').getSingle()).data;
      expect(version['user_version'], 50);
      expect(await _fxColumns(db), hasLength(8));
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .get();
      expect(tables.map((row) => row.data['name']),
          containsAll(officialRequiredColumns.keys));
      await validateFinanceDatabaseSchema(db);

      await db.into(db.wallets).insert(TransactionWallet(
            walletPk: 'wallet-new',
            name: 'New Wallet',
            dateCreated: DateTime.fromMillisecondsSinceEpoch(1766880000 * 1000),
            order: 0,
            decimals: 2,
          ));
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-new'),
          {'archived': 0, 'emoji_icon_name': null});
      await db.customStatement(
          'UPDATE wallets SET archived = 1, emoji_icon_name = ? WHERE wallet_pk = ?',
          ['💵', 'wallet-new']);
      final wallet = await db.getWalletInstance('wallet-new');
      await db.createOrUpdateWallet(wallet.copyWith(name: 'Renamed'));
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-new'),
          {'archived': 1, 'emoji_icon_name': '💵'});
    } finally {
      await db.close();
    }
  });

  test('edits clear nullable fields while preserving defaults and new keys',
      () async {
    final file = File('${tempDir.path}/nullable-edits.sqlite');
    await _createOfficialDatabase(file, 49);
    final db = FinanceDatabase(NativeDatabase(file));
    try {
      const timestamp = 1766880000;
      await db.customStatement(
          "UPDATE wallets SET colour = 'blue', icon_name = 'icon', currency_format = 'fmt' WHERE wallet_pk = 'wallet-usd'");
      await db.customStatement(
          "UPDATE categories SET main_category_pk = 'cat-food', colour = 'red', icon_name = 'ico', emoji_icon_name = '🍔' WHERE category_pk = 'cat-travel'");
      await db.customStatement(
          "UPDATE transactions SET sub_category_fk = 'cat-travel', note = 'original note', foreign_amount = 20, foreign_currency = 'eur', exchange_wallet_currency = 'usd', exchange_quote_amount = 21.8, exchange_rate = 1.09, exchange_rate_captured_at = ?, exchange_rate_date = '2026-12-25', exchange_confirmed_at = ? WHERE transaction_pk = 'tx-1'",
          [timestamp, timestamp]);

      // Single upsert paths clear nullable fields explicitly.
      final wallet = await db.getWalletInstance('wallet-usd');
      await db.createOrUpdateWallet(wallet.copyWith(
        name: 'Cleared Wallet',
        colour: const Value(null),
        iconName: const Value(null),
        currencyFormat: const Value(null),
      ));
      final walletRow = await db
          .customSelect(
              "SELECT colour, icon_name, currency_format FROM wallets WHERE wallet_pk = 'wallet-usd'")
          .getSingle();
      expect(walletRow.data['colour'], isNull);
      expect(walletRow.data['icon_name'], isNull);
      expect(walletRow.data['currency_format'], isNull);

      final category = await db.getCategoryInstance('cat-travel');
      await db.createOrUpdateCategory(
          category.copyWith(
            mainCategoryPk: const Value(null),
            colour: const Value(null),
            iconName: const Value(null),
            emojiIconName: const Value(null),
          ),
          updateSharedEntry: false);
      final categoryRow = await db
          .customSelect(
              "SELECT main_category_pk, colour, icon_name, emoji_icon_name FROM categories WHERE category_pk = 'cat-travel'")
          .getSingle();
      expect(categoryRow.data['main_category_pk'], isNull);
      expect(categoryRow.data['colour'], isNull);
      expect(categoryRow.data['icon_name'], isNull);
      expect(categoryRow.data['emoji_icon_name'], isNull);

      final transaction = await db.getTransactionFromPk('tx-1');
      await db.createOrUpdateTransaction(
          transaction.copyWith(
            note: '',
            subCategoryFk: const Value(null),
            foreignAmount: const Value(null),
            foreignCurrency: const Value(null),
            exchangeWalletCurrency: const Value(null),
            exchangeQuoteAmount: const Value(null),
            exchangeRate: const Value(null),
            exchangeRateCapturedAt: const Value(null),
            exchangeRateDate: const Value(null),
            exchangeConfirmedAt: const Value(null),
          ),
          updateSharedEntry: false);
      final txRow = await db
          .customSelect(
              "SELECT note, sub_category_fk, foreign_amount, foreign_currency, exchange_wallet_currency, exchange_quote_amount, exchange_rate, exchange_rate_captured_at, exchange_rate_date, exchange_confirmed_at FROM transactions WHERE transaction_pk = 'tx-1'")
          .getSingle();
      expect(txRow.data['note'], '');
      expect(txRow.data['sub_category_fk'], isNull);
      expect(txRow.data['foreign_amount'], isNull);
      expect(txRow.data['foreign_currency'], isNull);
      expect(txRow.data['exchange_wallet_currency'], isNull);
      expect(txRow.data['exchange_quote_amount'], isNull);
      expect(txRow.data['exchange_rate'], isNull);
      expect(txRow.data['exchange_rate_captured_at'], isNull);
      expect(txRow.data['exchange_rate_date'], isNull);
      expect(txRow.data['exchange_confirmed_at'], isNull);

      // Batch upsert paths also clear nullable fields explicitly.
      await db.customStatement(
          "UPDATE transactions SET sub_category_fk = 'cat-travel', note = 'batch note', foreign_amount = 10, foreign_currency = 'eur', exchange_rate = 1.2 WHERE transaction_pk = 'tx-2'");
      final tx2 = await db.getTransactionFromPk('tx-2');
      await db.updateBatchTransactionsOnly([
        tx2.copyWith(
          note: '',
          subCategoryFk: const Value(null),
          foreignAmount: const Value(null),
          foreignCurrency: const Value(null),
          exchangeRate: const Value(null),
        )
      ]);
      final tx2Row = await db
          .customSelect(
              "SELECT note, sub_category_fk, foreign_amount, foreign_currency, exchange_rate FROM transactions WHERE transaction_pk = 'tx-2'")
          .getSingle();
      expect(tx2Row.data['note'], '');
      expect(tx2Row.data['sub_category_fk'], isNull);
      expect(tx2Row.data['foreign_amount'], isNull);
      expect(tx2Row.data['foreign_currency'], isNull);
      expect(tx2Row.data['exchange_rate'], isNull);

      await db.customStatement(
          "UPDATE wallets SET colour = 'green', icon_name = 'batchicon' WHERE wallet_pk = 'wallet-eur'");
      final walletEur = await db.getWalletInstance('wallet-eur');
      await db.updateBatchWalletsOnly([
        walletEur.copyWith(
          colour: const Value(null),
          iconName: const Value(null),
        )
      ]);
      final walletEurRow = await db
          .customSelect(
              "SELECT colour, icon_name FROM wallets WHERE wallet_pk = 'wallet-eur'")
          .getSingle();
      expect(walletEurRow.data['colour'], isNull);
      expect(walletEurRow.data['icon_name'], isNull);

      await db.customStatement(
          "UPDATE categories SET main_category_pk = 'cat-food', colour = 'purple', icon_name = 'bico', emoji_icon_name = '🍔' WHERE category_pk = 'cat-travel'");
      final catAgain = await db.getCategoryInstance('cat-travel');
      await db.updateBatchCategoriesOnly([
        catAgain.copyWith(
          mainCategoryPk: const Value(null),
          colour: const Value(null),
          iconName: const Value(null),
          emojiIconName: const Value(null),
        )
      ]);
      final catAgainRow = await db
          .customSelect(
              "SELECT main_category_pk, colour, icon_name, emoji_icon_name FROM categories WHERE category_pk = 'cat-travel'")
          .getSingle();
      expect(catAgainRow.data['main_category_pk'], isNull);
      expect(catAgainRow.data['colour'], isNull);
      expect(catAgainRow.data['icon_name'], isNull);
      expect(catAgainRow.data['emoji_icon_name'], isNull);

      // Sync upserts must also overwrite stale nullable values with null.
      await db.customStatement(
          "UPDATE transactions SET sub_category_fk = 'cat-travel', foreign_amount = 30, foreign_currency = 'eur', exchange_rate = 1.3 WHERE transaction_pk = 'tx-1'");
      final syncTx = await db.getTransactionFromPk('tx-1');
      await db.processSyncLogs([
        SyncLog(
          updateLogType: UpdateLogType.Transaction,
          pk: 'tx-1',
          itemToUpdate: syncTx.copyWith(
            subCategoryFk: const Value(null),
            foreignAmount: const Value(null),
            foreignCurrency: const Value(null),
            exchangeRate: const Value(null),
          ),
          transactionDateTime: DateTime.now().add(const Duration(days: 1)),
        )
      ]);
      final syncTxRow = await db
          .customSelect(
              "SELECT sub_category_fk, foreign_amount, foreign_currency, exchange_rate FROM transactions WHERE transaction_pk = 'tx-1'")
          .getSingle();
      expect(syncTxRow.data['sub_category_fk'], isNull);
      expect(syncTxRow.data['foreign_amount'], isNull);
      expect(syncTxRow.data['foreign_currency'], isNull);
      expect(syncTxRow.data['exchange_rate'], isNull);

      await db.customStatement(
          "UPDATE wallets SET colour = 'syncblue', icon_name = 'syncicon' WHERE wallet_pk = 'wallet-usd'");
      final syncWallet = await db.getWalletInstance('wallet-usd');
      await db.processSyncLogs([
        SyncLog(
          updateLogType: UpdateLogType.TransactionWallet,
          pk: 'wallet-usd',
          itemToUpdate: syncWallet.copyWith(
            colour: const Value(null),
            iconName: const Value(null),
          ),
          transactionDateTime: DateTime.now().add(const Duration(days: 1)),
        )
      ]);
      final syncWalletRow = await db
          .customSelect(
              "SELECT colour, icon_name FROM wallets WHERE wallet_pk = 'wallet-usd'")
          .getSingle();
      expect(syncWalletRow.data['colour'], isNull);
      expect(syncWalletRow.data['icon_name'], isNull);

      // Insert path keeps defaults and generates new primary keys.
      await db.createOrUpdateWallet(
        TransactionWallet(
          walletPk: 'placeholder-wallet',
          name: 'Fresh Wallet',
          dateCreated:
              DateTime.fromMillisecondsSinceEpoch(timestamp * 1000),
          order: 99,
          decimals: 2,
        ),
        insert: true,
      );
      final freshWalletRow = await db
          .customSelect(
              "SELECT wallet_pk, archived, emoji_icon_name FROM wallets WHERE name = 'Fresh Wallet'")
          .getSingle();
      expect(freshWalletRow.data['wallet_pk'], isNot('placeholder-wallet'));
      expect(freshWalletRow.data['archived'], 0);
      expect(freshWalletRow.data['emoji_icon_name'], isNull);

      await db.createOrUpdateTransaction(
        Transaction(
          transactionPk: 'placeholder-tx',
          name: 'Fresh Tx',
          amount: -3,
          note: '',
          categoryFk: 'cat-food',
          walletFk: 'wallet-usd',
          dateCreated:
              DateTime.fromMillisecondsSinceEpoch(timestamp * 1000),
          income: false,
          paid: true,
          skipPaid: false,
        ),
        insert: true,
        updateSharedEntry: false,
      );
      final freshTxRow = await db
          .customSelect(
              "SELECT transaction_pk, original_date_due, upcoming_transaction_notification, created_another_future_transaction, sub_category_fk, foreign_amount FROM transactions WHERE name = 'Fresh Tx'")
          .getSingle();
      expect(freshTxRow.data['transaction_pk'], isNot('placeholder-tx'));
      expect(freshTxRow.data['original_date_due'], isNotNull);
      expect(freshTxRow.data['upcoming_transaction_notification'], 1);
      expect(freshTxRow.data['created_another_future_transaction'], 0);
      expect(freshTxRow.data['sub_category_fk'], isNull);
      expect(freshTxRow.data['foreign_amount'], isNull);
    } finally {
      await db.close();
    }
  });

  test('deleting transactions clears tag links and keeps backups intact',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    database_global.sharedPreferences = await SharedPreferences.getInstance();

    final file = File('${tempDir.path}/deletions.sqlite');
    await _createOfficialDatabase(file, 49);
    final db = FinanceDatabase(NativeDatabase(file));
    database_global.database = db;
    try {
      const timestamp = 1766880000;
      await db.customStatement(
          "INSERT INTO transaction_to_tag_links (transaction_pk, tag_pk) VALUES ('tx-2', 'tag-1')");
      await db.customStatement(
          "INSERT INTO transactions (transaction_pk, name, amount, note, category_fk, wallet_fk, date_created, date_time_modified, paid) VALUES "
          "('tx-sync', 'Sync delete', -1, '', 'cat-food', 'wallet-usd', $timestamp, $timestamp, 1), "
          "('tx-3', 'Wallet delete', -2, '', 'cat-travel', 'wallet-usd', $timestamp, $timestamp, 1), "
          "('tx-4', 'Category delete', -3, '', 'cat-travel', 'wallet-eur', $timestamp, $timestamp, 1), "
          "('tx-keep', 'Keep', -4, '', 'cat-food', 'wallet-eur', $timestamp, $timestamp, 1)");
      await db.customStatement(
          "INSERT INTO transaction_to_tag_links (transaction_pk, tag_pk) VALUES "
          "('tx-sync', 'tag-1'), ('tx-3', 'tag-1'), ('tx-4', 'tag-1')");

      await db.processSyncLogs([
        SyncLog(
          deleteLogType: DeleteLogType.Transaction,
          pk: 'tx-sync',
          transactionDateTime: DateTime.now().add(const Duration(days: 1)),
        )
      ]);
      expect(
          (await db
                  .customSelect(
                      "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-sync'")
                  .getSingle())
              .data['count'],
          0);

      await db.deleteTransaction('tx-1', updateSharedEntry: false);
      expect(
          (await db
                  .customSelect(
                      "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-1'")
                  .getSingle())
              .data['count'],
          0);

      await db.deleteTransactions(['tx-2'], updateSharedEntry: false);
      expect(
          (await db
                  .customSelect(
                      "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-2'")
                  .getSingle())
              .data['count'],
          0);

      await db.deleteWalletsTransactions('wallet-usd');
      expect(
          (await db
                  .customSelect(
                      "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-3'")
                  .getSingle())
              .data['count'],
          0);

      await db.deleteCategoryTransactions('cat-travel');
      expect(
          (await db
                  .customSelect(
                      "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-4'")
                  .getSingle())
              .data['count'],
          0);

      expect(
          (await db
                  .customSelect(
                      'SELECT COUNT(*) AS count FROM transaction_to_tag_links')
                  .getSingle())
              .data['count'],
          0);
      expect(
          (await db
                  .customSelect('SELECT COUNT(*) AS count FROM tags')
                  .getSingle())
              .data['count'],
          1);
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
      final integrity =
          await db.customSelect('PRAGMA integrity_check').getSingle();
      expect(integrity.data['integrity_check'], 'ok');
    } finally {
      await db.close();
    }

    final backupFile = File('${tempDir.path}/deletions-backup.sqlite');
    await file.copy(backupFile.path);
    final backup = FinanceDatabase(NativeDatabase(backupFile));
    try {
      expect(
          (await backup
                  .customSelect(
                      'SELECT COUNT(*) AS count FROM transaction_to_tag_links')
                  .getSingle())
              .data['count'],
          0);
      expect(
          (await backup
                  .customSelect('SELECT COUNT(*) AS count FROM tags')
                  .getSingle())
              .data['count'],
          1);
      final rows = await backup
          .getTransactionCategoryWithDay(null, null,
              budgetTransactionFilters: null,
              memberTransactionFilters: null)
          .first;
      expect(rows.map((row) => row.transaction.transactionPk).toSet(),
          {'tx-keep'});
      expect(await backup.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty);
      expect(
          (await backup.customSelect('PRAGMA integrity_check').getSingle())
              .data['integrity_check'],
          'ok');
      expect((await backup.getSettings()).settingsJSON, '{}');
    } finally {
      await backup.close();
    }
  });

  test('failed transaction delete rolls back delete log, links and rows',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    database_global.sharedPreferences = await SharedPreferences.getInstance();
    final file = File('${tempDir.path}/failed-delete.sqlite');
    await _createOfficialDatabase(file, 49);
    final db = FinanceDatabase(NativeDatabase(file));
    database_global.database = db;
    try {
      await db.customStatement(
          "UPDATE transactions SET shared_key = 'shared-1' WHERE transaction_pk = 'tx-1'");
      await db.customStatement(
          "CREATE TRIGGER fail_tx_delete BEFORE DELETE ON transactions WHEN OLD.transaction_pk = 'tx-1' BEGIN SELECT RAISE(ABORT, 'synthetic delete failure'); END");

      Future<void> expectUnchanged() async {
        Future<int> count(String sql) async =>
            (await db.customSelect(sql).getSingle()).data['count'] as int;
        expect(
            await count(
                "SELECT COUNT(*) AS count FROM transactions WHERE transaction_pk = 'tx-1'"),
            1);
        expect(
            await count(
                "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-1'"),
            1);
        expect(
            await count('SELECT COUNT(*) AS count FROM delete_logs'), 1);
        expect(await count('SELECT COUNT(*) AS count FROM tags'), 1);
      }

      final attempts = <Future Function()>[
        () => db.deleteTransaction('tx-1', updateSharedEntry: false),
        () => db.deleteTransactions(['tx-1'], updateSharedEntry: false),
        () => db.deleteCategoryTransactions('cat-food'),
        () => db.deleteWalletsTransactions('wallet-usd'),
        () => db.deleteFromSharedTransaction('shared-1'),
      ];
      for (final attempt in attempts) {
        await expectLater(
            attempt(),
            throwsA(predicate((error) =>
                error.toString().contains('synthetic delete failure'))));
        await expectUnchanged();
      }
    } finally {
      await db.close();
    }
  });

  test('deletes large transaction sets in chunks', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    database_global.sharedPreferences = await SharedPreferences.getInstance();
    final file = File('${tempDir.path}/chunked-delete.sqlite');
    await _createOfficialDatabase(file, 49);
    final db = FinanceDatabase(NativeDatabase(file));
    database_global.database = db;
    try {
      const timestamp = 1766880000;
      final pks = List.generate(1005, (index) => 'bulk-$index');
      for (var start = 0; start < pks.length; start += 200) {
        final end =
            start + 200 < pks.length ? start + 200 : pks.length;
        final chunk = pks.sublist(start, end);
        final transactionValues = chunk
            .map((pk) =>
                "('$pk', 'Bulk', -1, '', 'cat-travel', 'wallet-eur', $timestamp, $timestamp, 1)")
            .join(', ');
        await db.customStatement(
            "INSERT INTO transactions (transaction_pk, name, amount, note, category_fk, wallet_fk, date_created, date_time_modified, paid) VALUES $transactionValues");
        final linkValues =
            chunk.map((pk) => "('$pk', 'tag-1')").join(', ');
        await db.customStatement(
            "INSERT INTO transaction_to_tag_links (transaction_pk, tag_pk) VALUES $linkValues");
      }

      Future<int> count(String sql) async =>
          (await db.customSelect(sql).getSingle()).data['count'] as int;
      final logsBefore = await count('SELECT COUNT(*) AS count FROM delete_logs');

      final deleted =
          await db.deleteTransactions(pks, updateSharedEntry: false);
      expect(deleted, 1005);
      expect(await count('SELECT COUNT(*) AS count FROM delete_logs'),
          logsBefore + 1005);
      expect(
          await count(
              "SELECT COUNT(*) AS count FROM transactions WHERE transaction_pk LIKE 'bulk-%'"),
          0);
      expect(
          await count(
              "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk LIKE 'bulk-%'"),
          0);
      expect(
          await count(
              "SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = 'tx-1'"),
          1);
    } finally {
      await db.close();
    }
  });

  test('upgrades official v49, preserves data/tags, queries and edits safely',
      () async {
    final file = File('${tempDir.path}/official-v49.sqlite');
    await _createOfficialDatabase(file, 49);

    var db = FinanceDatabase(NativeDatabase(file));
    try {
      final version =
          (await db.customSelect('PRAGMA user_version').getSingle()).data;
      expect(version['user_version'], 50);
      expect(await _fxColumns(db), [
        'exchange_confirmed_at',
        'exchange_quote_amount',
        'exchange_rate',
        'exchange_rate_captured_at',
        'exchange_rate_date',
        'exchange_wallet_currency',
        'foreign_amount',
        'foreign_currency',
      ]);
      final txColumns =
          await db.customSelect('PRAGMA table_info("transactions")').get();
      for (final column in txColumns) {
        if (foreignExpenseColumnDefinitions
            .containsKey(column.data['name'])) {
          expect(column.data['notnull'], 0);
        }
      }

      final settings = await db.getSettings();
      expect(settings.settingsJSON, '{}');
      expect((await db.getAllWallets()).length, 2);

      final tags = await db
          .customSelect(
              'SELECT name, archived, emoji_icon_name FROM tags WHERE tag_pk = ?',
              variables: [Variable<String>('tag-1')])
          .getSingle();
      expect(tags.data['name'], 'Trip');
      expect(tags.data['archived'], 1);
      expect(tags.data['emoji_icon_name'], '✈️');
      final links = await db
          .customSelect(
              'SELECT transaction_pk, tag_pk FROM transaction_to_tag_links')
          .get();
      expect(links.length, 1);
      expect(links.single.data['transaction_pk'], 'tx-1');
      expect(links.single.data['tag_pk'], 'tag-1');

      final rows = await db
          .getTransactionCategoryWithDay(null, null,
              budgetTransactionFilters: null,
              memberTransactionFilters: null)
          .first;
      expect(rows.map((row) => row.transaction.transactionPk).toSet(),
          {'tx-1', 'tx-2'});
      expect(await db.watchTotalOfWalletNoConversion('wallet-usd').first,
          closeTo(-12.50, 1e-9));

      // Normal edits must not reset official-only columns or drop tags.
      final wallet = await db.getWalletInstance('wallet-usd');
      await db.createOrUpdateWallet(wallet.copyWith(name: 'USD Renamed'));
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-usd'),
          {'archived': 1, 'emoji_icon_name': '💵'});
      await db.updateBatchWalletsOnly(
          [wallet.copyWith(name: 'USD Batch Renamed')]);
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-usd'),
          {'archived': 1, 'emoji_icon_name': '💵'});
      await db.customStatement(
          'UPDATE wallets SET "order" = 7 WHERE wallet_pk = ?',
          ['wallet-usd']);
      await db.fixOrderWallets();
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-usd'),
          {'archived': 1, 'emoji_icon_name': '💵'});

      final category = await db.getCategoryInstance('cat-food');
      await db.createOrUpdateCategory(category.copyWith(name: 'Food Renamed'),
          updateSharedEntry: false);
      expect(await _hiddenValues(db, 'categories', 'category_pk', 'cat-food'),
          {'archived': 1});
      await db.updateBatchCategoriesOnly(
          [category.copyWith(name: 'Food Batch Renamed')]);
      expect(await _hiddenValues(db, 'categories', 'category_pk', 'cat-food'),
          {'archived': 1});
      await db.customStatement(
          'UPDATE categories SET "order" = 5 WHERE category_pk = ?',
          ['cat-food']);
      await db.fixOrderCategories();
      expect(await _hiddenValues(db, 'categories', 'category_pk', 'cat-food'),
          {'archived': 1});

      final title = (await db.getAllAssociatedTitles()).single;
      await db.createOrUpdateAssociatedTitle(title.copyWith(title: 'Rent 2'));
      expect(
          await _hiddenValues(
              db, 'associated_titles', 'associated_title_pk', 'title-1'),
          {'archived': 1});
      await db.updateBatchAssociatedTitlesOnly(
          [title.copyWith(title: 'Rent 3')]);
      expect(
          await _hiddenValues(
              db, 'associated_titles', 'associated_title_pk', 'title-1'),
          {'archived': 1});

      final template =
          (await db.select(db.scannerTemplates).get()).single;
      await db.createOrUpdateScannerTemplate(
          template.copyWith(templateName: 'Receipt 2'));
      expect(
          await _hiddenValues(db, 'scanner_templates', 'scanner_template_pk',
              'scanner-1'),
          {'default_title': 'Auto Title'});

      final transaction = await db.getTransactionFromPk('tx-1');
      await db.createOrUpdateTransaction(
          transaction.copyWith(note: 'edited note'),
          updateSharedEntry: false);
      expect((await db.getTransactionFromPk('tx-1')).note, 'edited note');
      final linksAfterEdit = await db
          .customSelect(
              'SELECT tag_pk FROM transaction_to_tag_links WHERE transaction_pk = ?',
              variables: [Variable<String>('tx-1')])
          .get();
      expect(linksAfterEdit.map((row) => row.data['tag_pk']).toList(),
          ['tag-1']);
      // createOrUpdateTransaction also refreshes the category row.
      expect(await _hiddenValues(db, 'categories', 'category_pk', 'cat-food'),
          {'archived': 1});

      await db.updateBatchTransactionsOnly(
          [(await db.getTransactionFromPk('tx-1')).copyWith(amount: -15.0)]);
      final edited = await db.getTransactionFromPk('tx-1');
      expect(edited.amount, -15.0);
      expect(edited.note, 'edited note');
      expect(
          (await db
                  .customSelect(
                      'SELECT COUNT(*) AS count FROM transaction_to_tag_links WHERE transaction_pk = ?',
                      variables: [Variable<String>('tx-1')])
                  .getSingle())
              .data['count'],
          1);
      final editedRows = await db
          .getTransactionCategoryWithDay(null, null,
              budgetTransactionFilters: null,
              memberTransactionFilters: null)
          .first;
      expect(editedRows.map((row) => row.transaction.transactionPk).toSet(),
          {'tx-1', 'tx-2'});
    } finally {
      await db.close();
    }

    // A valid v50 database reopens without another migration.
    db = FinanceDatabase(NativeDatabase(file));
    try {
      expect((await db.getTransactionFromPk('tx-1')).amount, -15.0);
      expect((await db.getSettings()).settingsJSON, '{}');
      expect(
          (await db
                  .customSelect('SELECT COUNT(*) AS count FROM tags')
                  .getSingle())
              .data['count'],
          1);
    } finally {
      await db.close();
    }
  });

  test('upgrades mislabeled official v47 without FX columns', () async {
    final file = File('${tempDir.path}/official-mislabeled-v47.sqlite');
    await _createOfficialDatabase(file, 47);

    final db = FinanceDatabase(NativeDatabase(file));
    try {
      final version =
          (await db.customSelect('PRAGMA user_version').getSingle()).data;
      expect(version['user_version'], 50);
      expect(await _fxColumns(db), hasLength(8));
      expect((await db.getSettings()).settingsJSON, '{}');
      final rows = await db
          .getTransactionCategoryWithDay(null, null,
              budgetTransactionFilters: null,
              memberTransactionFilters: null)
          .first;
      expect(rows.map((row) => row.transaction.transactionPk).toSet(),
          {'tx-1', 'tx-2'});
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-usd'),
          {'archived': 1, 'emoji_icon_name': '💵'});
      expect(
          (await db
                  .customSelect('SELECT COUNT(*) AS count FROM tags')
                  .getSingle())
              .data['count'],
          1);
    } finally {
      await db.close();
    }
  });

  test('upgrades genuine v47 FX database and adds official additions',
      () async {
    final file = File('${tempDir.path}/fork-v47-fx.sqlite');
    await _createForkV47Database(file);

    final db = FinanceDatabase(NativeDatabase(file));
    try {
      final version =
          (await db.customSelect('PRAGMA user_version').getSingle()).data;
      expect(version['user_version'], 50);
      expect(await _fxColumns(db), hasLength(8));

      final fx = await db.getTransactionFromPk('tx-fx');
      expect(fx.foreignAmount, 20);
      expect(fx.foreignCurrency, 'eur');
      expect(fx.exchangeRate, 1.09);
      expect(fx.exchangeConfirmedAt, isNull);

      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-usd'),
          {'archived': 0, 'emoji_icon_name': null});
      expect(await _hiddenValues(db, 'categories', 'category_pk', 'cat-food'),
          {'archived': 0});
      expect(
          await _hiddenValues(
              db, 'associated_titles', 'associated_title_pk', 'title-1'),
          {'archived': 0});
      expect(
          await _hiddenValues(db, 'scanner_templates', 'scanner_template_pk',
              'scanner-1'),
          {'default_title': null});
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .get();
      expect(tables.map((row) => row.data['name']),
          containsAll(['tags', 'transaction_to_tag_links']));

      final rows = await db
          .getTransactionCategoryWithDay(null, null,
              budgetTransactionFilters: null,
              memberTransactionFilters: null)
          .first;
      expect(rows.single.transaction.transactionPk, 'tx-fx');

      await db.customStatement(
          'UPDATE wallets SET archived = 1, emoji_icon_name = ? WHERE wallet_pk = ?',
          ['💵', 'wallet-usd']);
      final wallet = await db.getWalletInstance('wallet-usd');
      await db.createOrUpdateWallet(wallet.copyWith(name: 'USD Renamed'));
      expect(await _hiddenValues(db, 'wallets', 'wallet_pk', 'wallet-usd'),
          {'archived': 1, 'emoji_icon_name': '💵'});
    } finally {
      await db.close();
    }
  });

  test('rolls back a failed v47-to-v50 repair transaction', () async {
    final file = File('${tempDir.path}/rollback-v47.sqlite');
    await _createForkV47Database(file);
    final raw = _RawSchemaDatabase(NativeDatabase(file), 47);
    try {
      await raw.customStatement('CREATE VIEW tags AS SELECT 1');
    } finally {
      await raw.close();
    }
    final before = await _rawSnapshot(file, 47);

    final db = FinanceDatabase(NativeDatabase(file));
    try {
      await expectLater(
          db.customSelect('SELECT 1').get(),
          throwsA(isA<FinanceSchemaException>().having(
              (e) => e.message, 'message', contains('official schema'))));
    } finally {
      await db.close();
    }

    final after = await _rawSnapshot(file, 47);
    expect(after['user_version'], 47);
    expect(after['transaction_columns'], before['transaction_columns']);
    final check = _RawSchemaDatabase(NativeDatabase(file), 47);
    try {
      final walletColumns =
          await check.customSelect('PRAGMA table_info("wallets")').get();
      expect(walletColumns.map((r) => r.data['name']),
          isNot(anyOf(contains('archived'), contains('emoji_icon_name'))));
      final categoryColumns =
          await check.customSelect('PRAGMA table_info("categories")').get();
      expect(categoryColumns.map((r) => r.data['name']),
          isNot(contains('archived')));
      final row = await check
          .customSelect(
              'SELECT amount, foreign_amount, foreign_currency FROM transactions WHERE transaction_pk = ?',
              variables: [Variable<String>('tx-fx')])
          .getSingle();
      expect(row.data['amount'], -21.80);
      expect(row.data['foreign_amount'], 20);
      expect(row.data['foreign_currency'], 'eur');
    } finally {
      await check.close();
    }
  });

  test('rejects unknown, future, partial, and malformed v50 before writes',
      () async {
    final cases = <String, int>{
      'unknown-v48': 48,
      'future-v51': 51,
    };
    for (final entry in cases.entries) {
      final file = File('${tempDir.path}/${entry.key}.sqlite');
      await _createOfficialDatabase(file, entry.value);
      final before = await _rawSnapshot(file, entry.value);

      final db = FinanceDatabase(NativeDatabase(file));
      try {
        await expectLater(
            db.customSelect('SELECT 1').get(),
            throwsA(isA<FinanceSchemaException>().having((e) => e.message,
                'message', contains(entry.value == 48 ? 'Unknown' : 'newer'))));
      } finally {
        await db.close();
      }
      final after = await _rawSnapshot(file, entry.value);
      expect(after['user_version'], entry.value);
      expect(after['tables'], before['tables']);
      expect(after['transaction_columns'], before['transaction_columns']);
    }

    // Partial FX columns are rejected before any migration write.
    final partialFile = File('${tempDir.path}/partial-fx.sqlite');
    await _createOfficialDatabase(partialFile, 49);
    final raw = _RawSchemaDatabase(NativeDatabase(partialFile), 49);
    try {
      await raw.customStatement(
          'ALTER TABLE "transactions" ADD COLUMN "foreign_amount" REAL NULL');
    } finally {
      await raw.close();
    }
    final partialBefore = await _rawSnapshot(partialFile, 49);
    final partialDb = FinanceDatabase(NativeDatabase(partialFile));
    try {
      await expectLater(
          partialDb.customSelect('SELECT 1').get(),
          throwsA(isA<FinanceSchemaException>().having((e) => e.message,
              'message', contains('partial foreign-expense'))));
    } finally {
      await partialDb.close();
    }
    final partialAfter = await _rawSnapshot(partialFile, 49);
    expect(partialAfter['user_version'], 49);
    expect(partialAfter['transaction_columns'],
        partialBefore['transaction_columns']);

    // Malformed v50 (official schema without FX) must be guarded on open.
    final malformedFile = File('${tempDir.path}/malformed-v50.sqlite');
    await _createOfficialDatabase(malformedFile, 50);
    final malformedBefore = await _rawSnapshot(malformedFile, 50);
    final malformedDb = FinanceDatabase(NativeDatabase(malformedFile));
    try {
      await expectLater(
          malformedDb.customSelect('SELECT 1').get(),
          throwsA(isA<FinanceSchemaException>().having((e) => e.message,
              'message', contains('not compatible'))));
    } finally {
      await malformedDb.close();
    }
    final malformedAfter = await _rawSnapshot(malformedFile, 50);
    expect(malformedAfter['user_version'], 50);
    expect(malformedAfter['tables'], malformedBefore['tables']);
    expect(malformedAfter['transaction_columns'],
        malformedBefore['transaction_columns']);
  });
}
