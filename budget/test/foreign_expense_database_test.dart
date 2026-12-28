import 'dart:io';

import 'package:budget/database/schema_versions.dart';
import 'package:budget/database/tables.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

abstract class _LegacySchemaDatabase extends GeneratedDatabase {
  _LegacySchemaDatabase(QueryExecutor executor) : super(executor);

  int get legacyVersion;

  Iterable<DatabaseSchemaEntity> buildEntities(GeneratedDatabase db);

  late final Iterable<DatabaseSchemaEntity> _entities = buildEntities(this);

  @override
  int get schemaVersion => legacyVersion;

  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => _entities;

  @override
  Iterable<TableInfo> get allTables => allSchemaEntities.whereType<TableInfo>();

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async => m.createAll(),
      );
}

class _Schema45Database extends _LegacySchemaDatabase {
  _Schema45Database(super.executor);

  @override
  int get legacyVersion => 45;

  @override
  Iterable<DatabaseSchemaEntity> buildEntities(GeneratedDatabase db) =>
      Schema45(database: db).entities;
}

class _Schema46Database extends _LegacySchemaDatabase {
  _Schema46Database(super.executor);

  @override
  int get legacyVersion => 46;

  @override
  Iterable<DatabaseSchemaEntity> buildEntities(GeneratedDatabase db) =>
      Schema46(database: db).entities;
}

Future<void> _seedLegacyDatabase(File file, int version) async {
  final legacy = version == 46
      ? _Schema46Database(NativeDatabase(file))
      : _Schema45Database(NativeDatabase(file));
  try {
    await legacy.customStatement(
        "INSERT INTO wallets (wallet_pk, name, \"order\", date_created, currency) VALUES "
        "('wallet-legacy', 'Legacy', 0, 1766880000, 'usd'), "
        "('wallet-usd-1', 'USD 1', 1, 1766880000, 'usd'), "
        "('wallet-usd-2', 'USD 2', 2, 1766880000, 'usd'), "
        "('wallet-eur', 'EUR', 3, 1766880000, 'eur'), "
        "('wallet-try', 'TRY', 4, 1766880000, 'try'), "
        "('wallet-trl', 'TRL', 5, 1766880000, 'trl')");
    await legacy.customStatement(
        "INSERT INTO categories (category_pk, name, \"order\", date_created) "
        "VALUES ('cat-1', 'Travel', 0, 1766880000)");
    await legacy.customStatement(
        "INSERT INTO transactions (transaction_pk, name, amount, note, "
        "category_fk, wallet_fk, date_created, paid) VALUES "
        "('legacy-tx', 'Legacy expense', -15.25, 'legacy note', 'cat-1', "
        "'wallet-legacy', 1766880000, 1)");
  } finally {
    await legacy.close();
  }
}

Future<FinanceDatabase> _openDatabase(File file) async {
  final db = FinanceDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1').get();
  return db;
}

Future<AllWallets> _allWallets(FinanceDatabase db) async {
  final wallets = await db.select(db.wallets).get();
  return AllWallets(
    list: wallets,
    indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
  );
}

Future<double?> _walletBalance(FinanceDatabase db, String walletPk) {
  return db.watchTotalOfWalletNoConversion(walletPk).first;
}

void _expectForeignFields(
  Transaction transaction, {
  required double foreignAmount,
  required String foreignCurrency,
  required String walletCurrency,
  required double? quoteAmount,
  required double? rate,
  required DateTime? capturedAt,
  required String? rateDate,
  required DateTime? confirmedAt,
}) {
  expect(transaction.foreignAmount, foreignAmount);
  expect(transaction.foreignCurrency, foreignCurrency);
  expect(transaction.exchangeWalletCurrency, walletCurrency);
  expect(transaction.exchangeQuoteAmount, quoteAmount);
  expect(transaction.exchangeRate, rate);
  expect(transaction.exchangeRateCapturedAt?.millisecondsSinceEpoch,
      capturedAt?.millisecondsSinceEpoch);
  expect(transaction.exchangeRateDate, rateDate);
  expect(transaction.exchangeConfirmedAt?.millisecondsSinceEpoch,
      confirmedAt?.millisecondsSinceEpoch);
}

void main() {
  late Directory tempDir;
  late File dbFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cashew-fx-db-');
    dbFile = File('${tempDir.path}/backup-v46.sqlite');
    await _seedLegacyDatabase(dbFile, 46);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('a late migration failure leaves the v46 database unchanged', () async {
    final legacy = _Schema46Database(NativeDatabase(dbFile));
    await legacy.customStatement(
        'ALTER TABLE transactions ADD COLUMN exchange_confirmed_at INTEGER');
    await legacy.close();
    final db = FinanceDatabase(NativeDatabase(dbFile));
    try {
      await expectLater(db.customSelect('SELECT 1').get(),
          throwsA(predicate((e) => e.toString().contains('duplicate column'))));
    } finally {
      await db.close();
    }
    final reopened = _Schema46Database(NativeDatabase(dbFile));
    try {
      final version = await reopened
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data['user_version'], 46);
      final columns =
          await reopened.customSelect('PRAGMA table_info(transactions)').get();
      expect(columns.map((r) => r.data['name']),
          isNot(contains('foreign_amount')));
      final walletColumns =
          await reopened.customSelect('PRAGMA table_info(wallets)').get();
      expect(walletColumns.map((r) => r.data['name']),
          isNot(anyOf(contains('archived'), contains('emoji_icon_name'))));
      final tables = await reopened
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .get();
      expect(tables.map((r) => r.data['name']), isNot(contains('tags')));
      final row = await reopened
          .customSelect('SELECT amount FROM transactions')
          .getSingle();
      expect(row.data['amount'], -15.25);
    } finally {
      await reopened.close();
    }
  });

  test('migrates v46 backup, preserves rows, and round-trips expenses',
      () async {
    final captured = DateTime(2026, 12, 27, 9, 5);
    final confirmed = DateTime(2026, 12, 28, 11, 30);

    var db = await _openDatabase(dbFile);
    try {
      final version =
          (await db.customSelect('PRAGMA user_version').getSingle()).data;
      expect(version['user_version'], 50);

      final columns =
          await db.customSelect('PRAGMA table_info(transactions)').get();
      final addedColumns = <String, Map<String, Object?>>{
        for (final row in columns)
          if ((row.data['name'] as String).startsWith('exchange_') ||
              row.data['name'] == 'foreign_amount' ||
              row.data['name'] == 'foreign_currency')
            row.data['name'] as String: row.data,
      };
      expect(addedColumns.keys, {
        'foreign_amount',
        'foreign_currency',
        'exchange_wallet_currency',
        'exchange_quote_amount',
        'exchange_rate',
        'exchange_rate_captured_at',
        'exchange_rate_date',
        'exchange_confirmed_at',
      });
      for (final column in addedColumns.values) {
        expect(column['notnull'], 0);
      }

      final legacy = await db.getTransactionFromPk('legacy-tx');
      expect(legacy.name, 'Legacy expense');
      expect(legacy.amount, -15.25);
      expect(legacy.note, 'legacy note');
      expect(legacy.walletFk, 'wallet-legacy');
      expect(legacy.paid, isTrue);
      expect(legacy.foreignAmount, isNull);
      expect(legacy.foreignCurrency, isNull);
      expect(legacy.exchangeWalletCurrency, isNull);
      expect(legacy.exchangeQuoteAmount, isNull);
      expect(legacy.exchangeRate, isNull);
      expect(legacy.exchangeRateCapturedAt, isNull);
      expect(legacy.exchangeRateDate, isNull);
      expect(legacy.exchangeConfirmedAt, isNull);

      final estimate = Transaction(
        transactionPk: 'fx-expense',
        name: 'Hotel',
        amount: -21.80,
        note: 'original note',
        categoryFk: 'cat-1',
        walletFk: 'wallet-usd-1',
        dateCreated: DateTime(2026, 12, 27, 9),
        income: false,
        paid: true,
        skipPaid: false,
        foreignAmount: 20,
        foreignCurrency: 'eur',
        exchangeWalletCurrency: 'usd',
        exchangeQuoteAmount: 21.80,
        exchangeRate: 1.09,
        exchangeRateCapturedAt: captured,
        exchangeRateDate: '2026-12-25',
        exchangeConfirmedAt: null,
      );
      await db.createOrUpdateTransaction(estimate, updateSharedEntry: false);

      final stored = await db.getTransactionFromPk('fx-expense');
      _expectForeignFields(
        stored,
        foreignAmount: 20,
        foreignCurrency: 'eur',
        walletCurrency: 'usd',
        quoteAmount: 21.80,
        rate: 1.09,
        capturedAt: captured,
        rateDate: '2026-12-25',
        confirmedAt: null,
      );
      expect(stored.amount, -21.80);
      expect(await _walletBalance(db, 'wallet-usd-1'), closeTo(-21.80, 1e-9));
    } finally {
      await db.close();
    }

    // Ordinary note edits persist through Transaction.toCompanion(true) and
    // upsert, the path used by createOrUpdateTransaction.
    db = await _openDatabase(dbFile);
    try {
      final loaded = await db.getTransactionFromPk('fx-expense');
      final noteEdited = loaded.copyWith(note: 'edited note');
      await db.createOrUpdateTransaction(noteEdited, updateSharedEntry: false);
    } finally {
      await db.close();
    }

    db = await _openDatabase(dbFile);
    try {
      final edited = await db.getTransactionFromPk('fx-expense');
      expect(edited.transactionPk, 'fx-expense');
      expect(edited.note, 'edited note');
      expect(edited.amount, -21.80);
      _expectForeignFields(
        edited,
        foreignAmount: 20,
        foreignCurrency: 'eur',
        walletCurrency: 'usd',
        quoteAmount: 21.80,
        rate: 1.09,
        capturedAt: captured,
        rateDate: '2026-12-25',
        confirmedAt: null,
      );
      final count = await db
          .customSelect('SELECT COUNT(*) AS count FROM transactions '
              "WHERE wallet_fk = 'wallet-usd-1'")
          .getSingle();
      expect(count.data['count'], 1);
      expect(await _walletBalance(db, 'wallet-usd-1'), closeTo(-21.80, 1e-9));

      final confirmedEdit = edited.copyWith(
        amount: -22.14,
        exchangeConfirmedAt: Value(confirmed),
      );
      await db.createOrUpdateTransaction(confirmedEdit,
          updateSharedEntry: false);
    } finally {
      await db.close();
    }

    db = await _openDatabase(dbFile);
    try {
      final updated = await db.getTransactionFromPk('fx-expense');
      expect(updated.transactionPk, 'fx-expense');
      expect(updated.amount, -22.14);
      _expectForeignFields(
        updated,
        foreignAmount: 20,
        foreignCurrency: 'eur',
        walletCurrency: 'usd',
        quoteAmount: 21.80,
        rate: 1.09,
        capturedAt: captured,
        rateDate: '2026-12-25',
        confirmedAt: confirmed,
      );
      final count = await db
          .customSelect('SELECT COUNT(*) AS count FROM transactions '
              "WHERE wallet_fk = 'wallet-usd-1'")
          .getSingle();
      expect(count.data['count'], 1);
      expect(await _walletBalance(db, 'wallet-usd-1'), closeTo(-22.14, 1e-9));
    } finally {
      await db.close();
    }
  });

  test('upgrades an earlier backup through v46 and keeps old rows', () async {
    final olderFile = File('${tempDir.path}/backup-v45.sqlite');
    await _seedLegacyDatabase(olderFile, 45);

    final db = await _openDatabase(olderFile);
    try {
      final version =
          (await db.customSelect('PRAGMA user_version').getSingle()).data;
      expect(version['user_version'], 50);
      final legacy = await db.getTransactionFromPk('legacy-tx');
      expect(legacy.name, 'Legacy expense');
      expect(legacy.amount, -15.25);
      expect(legacy.note, 'legacy note');
      expect(legacy.walletFk, 'wallet-legacy');
      expect(legacy.paid, isTrue);
      expect(legacy.foreignAmount, isNull);
      expect(legacy.exchangeWalletCurrency, isNull);
      expect(await _walletBalance(db, 'wallet-legacy'), closeTo(-15.25, 1e-9));
    } finally {
      await db.close();
    }
  });

  test('guards wallet moves and preserves exact same-currency FX amounts',
      () async {
    final captured = DateTime(2026, 12, 27, 9, 5);
    final confirmed = DateTime(2026, 12, 28, 11, 30);

    final db = await _openDatabase(dbFile);
    try {
      await db.into(db.transactions).insert(Transaction(
            transactionPk: 'fx-usd',
            name: 'FX USD',
            amount: -22.14,
            note: 'usd fx',
            categoryFk: 'cat-1',
            walletFk: 'wallet-usd-1',
            dateCreated: DateTime(2026, 12, 27, 9),
            income: false,
            paid: true,
            skipPaid: false,
            foreignAmount: 20,
            foreignCurrency: 'eur',
            exchangeWalletCurrency: 'usd',
            exchangeQuoteAmount: 21.80,
            exchangeRate: 1.09,
            exchangeRateCapturedAt: captured,
            exchangeRateDate: '2026-12-25',
            exchangeConfirmedAt: confirmed,
          ));
      await db.into(db.transactions).insert(Transaction(
            transactionPk: 'ordinary-usd',
            name: 'Ordinary',
            amount: -5,
            note: 'no fx',
            categoryFk: 'cat-1',
            walletFk: 'wallet-usd-1',
            dateCreated: DateTime(2026, 12, 27, 10),
            income: false,
            paid: true,
            skipPaid: false,
          ));
      await db.into(db.transactions).insert(Transaction(
            transactionPk: 'fx-manual-try',
            name: 'FX Manual',
            amount: -10,
            note: 'manual confirmed',
            categoryFk: 'cat-1',
            walletFk: 'wallet-try',
            dateCreated: DateTime(2026, 12, 27, 11),
            income: false,
            paid: true,
            skipPaid: false,
            foreignAmount: 1500,
            foreignCurrency: 'jpy',
            exchangeWalletCurrency: 'try',
            exchangeRateCapturedAt: captured,
            exchangeConfirmedAt: confirmed,
          ));

      expect(await db.walletHasForeignExpenses('wallet-usd-1'), isTrue);
      expect(await db.walletHasForeignExpenses('wallet-try'), isTrue);
      expect(await db.walletHasForeignExpenses('wallet-eur'), isFalse);
      expect(await db.walletHasForeignExpenses('wallet-legacy'), isFalse);

      final manual = await db.getTransactionFromPk('fx-manual-try');
      _expectForeignFields(
        manual,
        foreignAmount: 1500,
        foreignCurrency: 'jpy',
        walletCurrency: 'try',
        quoteAmount: null,
        rate: null,
        capturedAt: captured,
        rateDate: null,
        confirmedAt: confirmed,
      );

      final allWallets = await _allWallets(db);

      // Mismatched destination currency refuses before writing any row,
      // including the ordinary transaction selected with the FX row.
      final fxUsd = await db.getTransactionFromPk('fx-usd');
      final ordinary = await db.getTransactionFromPk('ordinary-usd');
      expect(
        await db.moveWalletTransactions(
          allWallets,
          null,
          'wallet-eur',
          transactionsToMove: [fxUsd, ordinary],
        ),
        isFalse,
      );
      expect(
          (await db.getTransactionFromPk('fx-usd')).walletFk, 'wallet-usd-1');
      expect((await db.getTransactionFromPk('ordinary-usd')).walletFk,
          'wallet-usd-1');
      expect((await db.getTransactionFromPk('ordinary-usd')).amount, -5);

      // Fetching the whole source wallet also refuses when it contains FX rows.
      expect(
        await db.moveWalletTransactions(
            allWallets, 'wallet-usd-1', 'wallet-eur'),
        isFalse,
      );
      expect(
          (await db.getTransactionFromPk('fx-usd')).walletFk, 'wallet-usd-1');
      expect((await db.getTransactionFromPk('ordinary-usd')).walletFk,
          'wallet-usd-1');

      expect(
        await db.moveWalletTransactions(
          allWallets,
          null,
          'wallet-usd-2',
          transactionsToMove: [ordinary],
        ),
        isTrue,
      );
      final movedOrdinary = await db.getTransactionFromPk('ordinary-usd');
      expect(movedOrdinary.walletFk, 'wallet-usd-2');
      expect(movedOrdinary.amount, -5);

      // Same normalized currency moves the row and keeps the exact amount.
      expect(
        await db.moveWalletTransactions(
          allWallets,
          null,
          'wallet-usd-2',
          transactionsToMove: [fxUsd],
        ),
        isTrue,
      );
      final movedUsd = await db.getTransactionFromPk('fx-usd');
      expect(movedUsd.walletFk, 'wallet-usd-2');
      expect(movedUsd.amount, -22.14);
      _expectForeignFields(
        movedUsd,
        foreignAmount: 20,
        foreignCurrency: 'eur',
        walletCurrency: 'usd',
        quoteAmount: 21.80,
        rate: 1.09,
        capturedAt: captured,
        rateDate: '2026-12-25',
        confirmedAt: confirmed,
      );

      // 'trl' normalizes to 'try', so a try FX row can move to a TRL wallet
      // without converting its exact amount.
      expect(
        await db.moveWalletTransactions(
          allWallets,
          null,
          'wallet-trl',
          transactionsToMove: [manual],
        ),
        isTrue,
      );
      final movedTry = await db.getTransactionFromPk('fx-manual-try');
      expect(movedTry.walletFk, 'wallet-trl');
      expect(movedTry.amount, -10);
      _expectForeignFields(
        movedTry,
        foreignAmount: 1500,
        foreignCurrency: 'jpy',
        walletCurrency: 'try',
        quoteAmount: null,
        rate: null,
        capturedAt: captured,
        rateDate: null,
        confirmedAt: confirmed,
      );
      expect(await db.walletHasForeignExpenses('wallet-trl'), isTrue);
    } finally {
      await db.close();
    }
  });
}
