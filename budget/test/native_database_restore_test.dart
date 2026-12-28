import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:budget/database/native_database_restore.dart';
import 'package:budget/database/platform/native.dart' as native;
import 'package:budget/database/schema_versions.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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

class _Schema47Database extends _LegacySchemaDatabase {
  _Schema47Database(super.executor);

  @override
  int get legacyVersion => 47;

  @override
  Iterable<DatabaseSchemaEntity> buildEntities(GeneratedDatabase db) =>
      Schema47(database: db).entities;
}

_LegacySchemaDatabase _openLegacy(File file, int version) {
  final executor = NativeDatabase(file);
  switch (version) {
    case 45:
      return _Schema45Database(executor);
    case 46:
      return _Schema46Database(executor);
    case 47:
      return _Schema47Database(executor);
  }
  throw ArgumentError.value(version);
}

Future<void> _insertValidRows(GeneratedDatabase db,
    {String walletName = 'Backup Wallet',
    String transactionName = 'Backup Expense',
    String walletPk = 'wallet-backup',
    String categoryPk = 'category-backup',
    String transactionPk = 'transaction-backup'}) async {
  await db.customStatement(
    'INSERT INTO wallets (wallet_pk, name, "order", date_created, currency) '
    "VALUES ('$walletPk', '$walletName', 0, 1766880000, 'usd')",
  );
  await db.customStatement(
    'INSERT INTO categories (category_pk, name, "order", date_created) '
    "VALUES ('$categoryPk', 'Travel', 0, 1766880000)",
  );
  await db.customStatement(
    'INSERT INTO transactions (transaction_pk, name, amount, note, '
    'category_fk, wallet_fk, date_created, paid) VALUES '
    "('$transactionPk', '$transactionName', -12.5, 'backup note', "
    "'$categoryPk', '$walletPk', 1766880000, 1)",
  );
  final settingsJson = jsonEncode({
    'theme': 'dark',
    'animationSpeed': 1.25,
    'numLogins': 0,
    'homePageOrder': ['wallets'],
    'homePageOrderFullScreen': ['wallets', 'ORDER:LEFT'],
    'selectedWalletPk': walletPk,
    'hasOnboarded': false,
  }).replaceAll("'", "''");
  await db.customStatement(
    'INSERT INTO app_settings (settings_pk, settings_j_s_o_n, date_updated) '
    "VALUES (0, '$settingsJson', 1766880000)",
  );
}

Future<File> _writeValidBackup(
  Directory dir,
  String name, {
  int version = 47,
  String walletName = 'Backup Wallet',
  String transactionName = 'Backup Expense',
}) async {
  final file = File(p.join(dir.path, name));
  final db = _openLegacy(file, version);
  try {
    await _insertValidRows(
      db,
      walletName: walletName,
      transactionName: transactionName,
    );
  } finally {
    await db.close();
  }
  return file;
}

Future<void> _mutateLegacy(File file, int version,
    Future<void> Function(GeneratedDatabase) mutate) async {
  final db = _openLegacy(file, version);
  try {
    await db.customStatement('SELECT 1');
    await mutate(db);
  } finally {
    await db.close();
  }
}

Future<FinanceDatabase> _createActiveDatabase(File file,
    {String walletName = 'Active Wallet',
    String transactionName = 'Active Expense'}) async {
  final db = FinanceDatabase(NativeDatabase(file));
  await db.customStatement('SELECT 1');
  await _insertValidRows(
    db,
    walletName: walletName,
    transactionName: transactionName,
    walletPk: 'wallet-active',
    categoryPk: 'category-active',
    transactionPk: 'transaction-active',
  );
  return db;
}

Future<List<String>> _transactionNames(FinanceDatabase db) async {
  final rows = await db
      .customSelect(
        'SELECT name FROM transactions ORDER BY name',
      )
      .get();
  return rows.map((row) => row.data['name'] as String).toList();
}

Future<List<String>> _walletNames(FinanceDatabase db) async {
  final rows = await db
      .customSelect(
        'SELECT name FROM wallets ORDER BY name',
      )
      .get();
  return rows.map((row) => row.data['name'] as String).toList();
}

Future<List<File>> _recoveryFiles(Directory dir) async {
  final files = <File>[];
  await for (final entry in dir.list()) {
    if (entry is! File) continue;
    final name = p.basename(entry.path);
    if (name.startsWith('db.sqlite.recovery.') && !name.endsWith('.tmp')) {
      files.add(entry);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  return files;
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cashew-restore-');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
      'restores a valid legacy backup atomically and retains recovery snapshot',
      () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final oldBytes = await activeFile.readAsBytes();
    final candidate = await _writeValidBackup(tempDir, 'backup.sqlite',
        version: 45,
        walletName: 'Restored Wallet',
        transactionName: 'Restored Expense');
    final candidateBytes = await candidate.readAsBytes();

    var closed = false;
    var beforeCommitCalled = false;
    final service = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {
        closed = true;
        await active.close();
      },
      beforeCommit: () async {
        beforeCommitCalled = true;
        expect(closed, isFalse);
      },
    );

    final result = await service.restore(candidateBytes);

    expect(result.ok, isTrue);
    expect(result.requiresRestart, isTrue);
    expect(result.failure, isNull);
    expect(closed, isTrue);
    expect(beforeCommitCalled, isTrue);

    final recovered = await _recoveryFiles(tempDir);
    expect(recovered, hasLength(1));
    expect(await recovered.single.readAsBytes(), oldBytes);

    final reopened = FinanceDatabase(NativeDatabase(activeFile));
    try {
      expect(await _walletNames(reopened), ['Restored Wallet']);
      expect(await _transactionNames(reopened), ['Restored Expense']);
      final version =
          await reopened.customSelect('PRAGMA user_version').getSingle();
      expect(version.data.values.first, schemaVersionGlobal);
    } finally {
      await reopened.close();
    }

    final leftovers = await tempDir
        .list()
        .map((entry) => p.basename(entry.path))
        .where((name) => name.contains('.restore') || name.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
    expect(await File('${activeFile.path}-wal').exists(), isFalse);
    expect(await File('${activeFile.path}-shm').exists(), isFalse);
    expect(await File('${activeFile.path}-journal').exists(), isFalse);
  });

  test('rejects invalid candidates before active database or callbacks change',
      () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final originalBytes = await activeFile.readAsBytes();

    final validFile = await _writeValidBackup(tempDir, 'valid.sqlite');
    final validBytes = await validFile.readAsBytes();

    final triggerFile = await _writeValidBackup(tempDir, 'trigger.sqlite');
    await _mutateLegacy(triggerFile, 47, (db) async {
      await db.customStatement(
        'CREATE TRIGGER evil_trigger AFTER INSERT ON wallets '
        'BEGIN SELECT 1; END',
      );
    });
    final viewFile = await _writeValidBackup(tempDir, 'view.sqlite');
    await _mutateLegacy(viewFile, 47, (db) async {
      await db
          .customStatement('CREATE VIEW evil_view AS SELECT * FROM wallets');
    });
    final unknownTableFile = await _writeValidBackup(tempDir, 'unknown.sqlite');
    await _mutateLegacy(unknownTableFile, 47, (db) async {
      await db.customStatement('CREATE TABLE evil_table (id INTEGER)');
    });
    final versionFile = await _writeValidBackup(tempDir, 'version.sqlite');
    await _mutateLegacy(versionFile, 47, (db) async {
      await db.customStatement('PRAGMA user_version = 48');
    });
    final missingSettingsFile =
        await _writeValidBackup(tempDir, 'missing-settings.sqlite');
    await _mutateLegacy(missingSettingsFile, 47, (db) async {
      await db
          .customStatement('DELETE FROM app_settings WHERE settings_pk = 0');
    });
    final arraySettingsFile =
        await _writeValidBackup(tempDir, 'array-settings.sqlite');
    await _mutateLegacy(arraySettingsFile, 47, (db) async {
      await db.customStatement(
        "UPDATE app_settings SET settings_j_s_o_n = '[]' WHERE settings_pk = 0",
      );
    });
    final brokenJsonFile =
        await _writeValidBackup(tempDir, 'broken-json.sqlite');
    await _mutateLegacy(brokenJsonFile, 47, (db) async {
      await db.customStatement(
        "UPDATE app_settings SET settings_j_s_o_n = 'not-json' "
        'WHERE settings_pk = 0',
      );
    });
    final orphanFile = await _writeValidBackup(tempDir, 'orphan.sqlite');
    await _mutateLegacy(orphanFile, 47, (db) async {
      await db.customStatement(
        'INSERT INTO transactions (transaction_pk, name, amount, note, '
        'category_fk, wallet_fk, date_created, paid) VALUES '
        "('tx-orphan', 'Orphan', -1, 'orphan', 'missing-category', "
        "'missing-wallet', 1766880000, 1)",
      );
    });
    final dryRunFile =
        await _writeValidBackup(tempDir, 'dryrun.sqlite', version: 45);
    await _mutateLegacy(dryRunFile, 45, (db) async {
      await db.customStatement('PRAGMA user_version = 47');
    });

    final cases = <String, Uint8List>{
      'empty': Uint8List(0),
      'non-sqlite': Uint8List.fromList('not a database'.codeUnits),
      'malformed': Uint8List.sublistView(validBytes, 0, 100),
      'trigger': await triggerFile.readAsBytes(),
      'view': await viewFile.readAsBytes(),
      'unknown-table': await unknownTableFile.readAsBytes(),
      'unsupported-version': await versionFile.readAsBytes(),
      'missing-settings': await missingSettingsFile.readAsBytes(),
      'array-settings': await arraySettingsFile.readAsBytes(),
      'broken-json': await brokenJsonFile.readAsBytes(),
      'orphan-fk': await orphanFile.readAsBytes(),
      'dry-run-failure': await dryRunFile.readAsBytes(),
    };

    for (final entry in cases.entries) {
      var beforeCommitCalled = false;
      var closeCalled = false;
      final service = NativeDatabaseRestoreService(
        databaseDirectory: tempDir,
        closeActiveDatabase: () async {
          closeCalled = true;
          await active.close();
        },
        beforeCommit: () async {
          beforeCommitCalled = true;
        },
      );

      final result = await service.restore(entry.value);

      expect(result.ok, isFalse, reason: entry.key);
      expect(result.requiresRestart, isFalse, reason: entry.key);
      expect(result.failure, isNotNull, reason: entry.key);
      expect(beforeCommitCalled, isFalse, reason: entry.key);
      expect(closeCalled, isFalse, reason: entry.key);
      expect(await activeFile.readAsBytes(), originalBytes, reason: entry.key);
      expect(
        await (active.select(active.transactions)).get(),
        hasLength(1),
        reason: entry.key,
      );
    }

    // The exact rejection categories are stable and never expose raw errors.
    for (final check in [
      [cases['empty']!, DatabaseRestoreError.emptyFile],
      [cases['non-sqlite']!, DatabaseRestoreError.notSqlite],
      [cases['malformed']!, DatabaseRestoreError.malformed],
      [cases['trigger']!, DatabaseRestoreError.unsafeSchema],
      [cases['view']!, DatabaseRestoreError.unsafeSchema],
      [cases['unknown-table']!, DatabaseRestoreError.unsafeSchema],
      [cases['unsupported-version']!, DatabaseRestoreError.unsupportedVersion],
      [cases['missing-settings']!, DatabaseRestoreError.invalidSettings],
      [cases['array-settings']!, DatabaseRestoreError.invalidSettings],
      [cases['broken-json']!, DatabaseRestoreError.invalidSettings],
      [cases['orphan-fk']!, DatabaseRestoreError.integrityFailed],
      [cases['dry-run-failure']!, DatabaseRestoreError.dryRunFailed],
    ]) {
      final service = NativeDatabaseRestoreService(
        databaseDirectory: tempDir,
        closeActiveDatabase: () async {},
      );
      final result = await service.restore(check[0] as Uint8List);
      expect(result.failure, check[1], reason: check[1].toString());
    }

    await active.close();
  });

  test('supports v46 and already-current v47 backups', () async {
    for (final version in [46, 47]) {
      final caseDir = await tempDir.createTemp('v$version-');
      final activeFile = File(p.join(caseDir.path, 'db.sqlite'));
      final active = await _createActiveDatabase(activeFile);
      final candidate = await _writeValidBackup(
        caseDir,
        'backup.sqlite',
        version: version,
        walletName: 'Restored v$version',
        transactionName: 'Expense v$version',
      );
      var closed = false;
      final service = NativeDatabaseRestoreService(
        databaseDirectory: caseDir,
        closeActiveDatabase: () async {
          closed = true;
          await active.close();
        },
      );

      final result = await service.restore(await candidate.readAsBytes());

      expect(result.ok, isTrue, reason: 'v$version');
      expect(closed, isTrue);
      final reopened = FinanceDatabase(NativeDatabase(activeFile));
      try {
        expect(await _walletNames(reopened), ['Restored v$version']);
        expect(await _transactionNames(reopened), ['Expense v$version']);
      } finally {
        await reopened.close();
      }
    }
  });

  test(
      'cancellation before commit leaves active database and callbacks untouched',
      () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final originalBytes = await activeFile.readAsBytes();
    final candidate = await _writeValidBackup(tempDir, 'candidate.sqlite');
    final candidateBytes = await candidate.readAsBytes();

    var checks = 0;
    var beforeCommitCalled = false;
    var closeCalled = false;
    final service = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {
        closeCalled = true;
        await active.close();
      },
      beforeCommit: () async {
        beforeCommitCalled = true;
      },
      isCancelled: () {
        checks++;
        return checks >= 2;
      },
    );

    final result = await service.restore(candidateBytes);

    expect(result.ok, isFalse);
    expect(result.failure, DatabaseRestoreError.cancelled);
    expect(result.requiresRestart, isFalse);
    expect(beforeCommitCalled, isFalse);
    expect(closeCalled, isFalse);
    expect(await activeFile.readAsBytes(), originalBytes);
    expect(await (active.select(active.transactions)).get(), hasLength(1));
    await active.close();
  });

  test('busy guard rejects a concurrent restore without touching active data',
      () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final candidate = await _writeValidBackup(tempDir, 'candidate.sqlite');
    final candidateBytes = await candidate.readAsBytes();
    final entered = Completer<void>();
    final release = Completer<void>();

    final first = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {
        await active.close();
      },
      beforeCommit: () async {
        entered.complete();
        await release.future;
      },
    );
    final second = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {},
    );

    final firstFuture = first.restore(candidateBytes);
    try {
      await entered.future;
      final blocked = await second.restore(candidateBytes);
      expect(blocked.ok, isFalse);
      expect(blocked.failure, DatabaseRestoreError.busy);
      expect(blocked.requiresRestart, isFalse);
      release.complete();
      final completed = await firstFuture;
      expect(completed.ok, isTrue);
    } finally {
      if (!release.isCompleted) release.complete();
      await firstFuture.catchError((_) =>
          const DatabaseRestoreResult.failure(DatabaseRestoreError.busy));
    }
  });

  test('active WAL/journal sidecar blocks overwrite and keeps old data',
      () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    await active.close();
    final originalBytes = await activeFile.readAsBytes();
    final staleWal = File('${activeFile.path}-wal');
    await staleWal.writeAsString('stale wal');
    final candidate = await _writeValidBackup(tempDir, 'candidate.sqlite');

    final service = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {},
    );

    final result = await service.restore(await candidate.readAsBytes());

    expect(result.ok, isFalse);
    expect(result.failure, DatabaseRestoreError.activeJournalPresent);
    expect(result.requiresRestart, isTrue);
    expect(await activeFile.readAsBytes(), originalBytes);
    expect(await staleWal.exists(), isTrue);
    expect(await _recoveryFiles(tempDir), isEmpty);
    final reopened = FinanceDatabase(NativeDatabase(activeFile));
    try {
      expect(await _walletNames(reopened), ['Active Wallet']);
    } finally {
      await reopened.close();
    }
  });

  test('close failure and snapshot failure protect the original database',
      () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final originalBytes = await activeFile.readAsBytes();
    final candidate = await _writeValidBackup(tempDir, 'candidate.sqlite');
    final candidateBytes = await candidate.readAsBytes();

    final closeFailure = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {
        throw StateError('private close detail');
      },
    );
    final closeResult = await closeFailure.restore(candidateBytes);
    expect(closeResult.ok, isFalse);
    expect(closeResult.failure, DatabaseRestoreError.closeFailed);
    expect(closeResult.requiresRestart, isTrue);
    expect(await activeFile.readAsBytes(), originalBytes);
    expect(await (active.select(active.transactions)).get(), hasLength(1));

    final snapshotFailure = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      recoveryFileName: p.join('missing', 'recovery'),
      closeActiveDatabase: () async {
        await active.close();
      },
    );
    final snapshotResult = await snapshotFailure.restore(candidateBytes);
    expect(snapshotResult.ok, isFalse);
    expect(snapshotResult.failure, DatabaseRestoreError.snapshotFailed);
    expect(snapshotResult.requiresRestart, isTrue);
    expect(await activeFile.readAsBytes(), originalBytes);
  });

  test('validates WAL-mode candidate and swaps a single clean database file',
      () async {
    final candidateFile = File(p.join(tempDir.path, 'wal-backup.sqlite'));
    final candidateDb = FinanceDatabase(NativeDatabase(candidateFile));
    try {
      await candidateDb.customStatement('SELECT 1');
      await candidateDb.customSelect('PRAGMA journal_mode = WAL').get();
      await candidateDb.customStatement(
        "INSERT INTO wallets (wallet_pk, name, \"order\", date_created, "
        "currency) VALUES ('wallet-wal', 'WAL Wallet', 0, 1766880000, 'usd')",
      );
      await candidateDb.customStatement(
        "INSERT INTO categories (category_pk, name, \"order\", date_created) "
        "VALUES ('category-wal', 'WAL Category', 0, 1766880000)",
      );
      await candidateDb.customStatement(
        'INSERT INTO transactions (transaction_pk, name, amount, note, '
        'category_fk, wallet_fk, date_created, paid) VALUES '
        "('transaction-wal', 'WAL Expense', -4.5, 'wal', 'category-wal', "
        "'wallet-wal', 1766880000, 1)",
      );
      await candidateDb.customStatement(
        'INSERT INTO app_settings (settings_pk, settings_j_s_o_n, date_updated) '
        "VALUES (0, '{}', 1766880000)",
      );
    } finally {
      await candidateDb.close();
    }
    final candidateBytes = await candidateFile.readAsBytes();
    // WAL mode is persisted in the header; the restored file must work alone.
    expect(candidateBytes[18], 2);

    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final service = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {
        await active.close();
      },
    );

    final result = await service.restore(candidateBytes);
    expect(result.ok, isTrue);

    expect(await File('${activeFile.path}-wal').exists(), isFalse);
    expect(await File('${activeFile.path}-shm').exists(), isFalse);
    final reopened = FinanceDatabase(NativeDatabase(activeFile));
    try {
      expect(await _walletNames(reopened), ['WAL Wallet']);
      expect(await _transactionNames(reopened), ['WAL Expense']);
      final mode =
          await reopened.customSelect('PRAGMA journal_mode').getSingle();
      expect('${mode.data.values.first}'.toLowerCase(), 'delete');
    } finally {
      await reopened.close();
    }
  });

  test('each restore keeps a distinct recovery snapshot', () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final originalBytes = await activeFile.readAsBytes();
    final firstCandidate = await _writeValidBackup(
      tempDir,
      'first.sqlite',
      walletName: 'First Wallet',
      transactionName: 'First Expense',
    );
    final firstService = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {
        await active.close();
      },
    );
    final firstResult =
        await firstService.restore(await firstCandidate.readAsBytes());
    expect(firstResult.ok, isTrue);

    final firstRestoredBytes = await activeFile.readAsBytes();
    final afterFirst = await _recoveryFiles(tempDir);
    expect(afterFirst, hasLength(1));
    expect(await afterFirst.single.readAsBytes(), originalBytes);

    final secondCandidate = await _writeValidBackup(
      tempDir,
      'second.sqlite',
      walletName: 'Second Wallet',
      transactionName: 'Second Expense',
    );
    final secondService = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      closeActiveDatabase: () async {},
    );
    final secondResult =
        await secondService.restore(await secondCandidate.readAsBytes());
    expect(secondResult.ok, isTrue);

    final afterSecond = await _recoveryFiles(tempDir);
    expect(afterSecond, hasLength(2));
    var foundOriginal = false;
    var foundFirstRestored = false;
    for (final file in afterSecond) {
      final bytes = await file.readAsBytes();
      if (_sameBytes(bytes, originalBytes)) foundOriginal = true;
      if (_sameBytes(bytes, firstRestoredBytes)) foundFirstRestored = true;
    }
    expect(foundOriginal, isTrue);
    expect(foundFirstRestored, isTrue);

    final olderSnapshot =
        afterSecond.firstWhere((file) => file.path == afterFirst.single.path);
    expect(await olderSnapshot.readAsBytes(), originalBytes);

    final reopened = FinanceDatabase(NativeDatabase(activeFile));
    try {
      expect(await _walletNames(reopened), ['Second Wallet']);
      expect(await _transactionNames(reopened), ['Second Expense']);
    } finally {
      await reopened.close();
    }
  });

  test('a live WAL snapshot restores with tags and the latest edit', () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final source = FinanceDatabase(
        NativeDatabase(File(p.join(tempDir.path, 'source.sqlite'))));
    addTearDown(source.close);
    await source.customSelect('PRAGMA journal_mode = WAL').get();
    await _insertValidRows(source);
    await source.customStatement(
        "INSERT INTO tags (tag_pk, name, date_created, \"order\") VALUES ('tag', 'Trip', 1766880000, 0)");
    await source.customStatement(
        "INSERT INTO transaction_to_tag_links (transaction_pk, tag_pk) VALUES ('transaction-backup', 'tag')");
    final snapshot = await native.snapshotDatabase(source, tempDir);
    final service = NativeDatabaseRestoreService(
      databaseDirectory: tempDir,
      markSettingsPending: true,
      closeActiveDatabase: () async {
        await active.close();
      },
    );

    final result = await service.restore(snapshot.dbFileBytes);

    expect(result.ok, isTrue);
    final reopened = FinanceDatabase(NativeDatabase(activeFile));
    try {
      expect(await hasPendingLocalRestore(reopened), isTrue);
      await finishLocalRestore(reopened);
      expect(await hasPendingLocalRestore(reopened), isFalse);
      expect(await _walletNames(reopened), ['Backup Wallet']);
      expect(
          (await reopened
                  .customSelect('SELECT tag_pk FROM transaction_to_tag_links')
                  .getSingle())
              .data['tag_pk'],
          'tag');
    } finally {
      await reopened.close();
    }
  });

  test('rejects invalid critical settings types', () async {
    final activeFile = File(p.join(tempDir.path, 'db.sqlite'));
    final active = await _createActiveDatabase(activeFile);
    final originalBytes = await activeFile.readAsBytes();
    final validSettings = <String, dynamic>{
      'theme': 'dark',
      'animationSpeed': 1.25,
      'numLogins': 0,
      'homePageOrder': ['wallets'],
      'homePageOrderFullScreen': ['wallets', 'ORDER:LEFT'],
      'selectedWalletPk': '0',
      'hasOnboarded': false,
    };
    final invalidCases = <String, Map<String, dynamic>>{
      'animationSpeed string': {'animationSpeed': 'fast'},
      'animationSpeed zero': {'animationSpeed': 0},
      'animationSpeed negative': {'animationSpeed': -1.0},
      'animationSpeed nan': {'animationSpeed': 'NaN'},
      'numLogins string': {'numLogins': '0'},
      'numLogins double': {'numLogins': 1.5},
      'homePageOrder string': {'homePageOrder': 'wallets'},
      'homePageOrder non-string item': {
        'homePageOrder': ['wallets', 2]
      },
      'homePageOrderFullScreen string': {'homePageOrderFullScreen': 'wallets'},
      'selectedWalletPk int': {'selectedWalletPk': 0},
      'selectedWalletPk null': {'selectedWalletPk': null},
      'hasOnboarded string': {'hasOnboarded': 'true'},
      'hasOnboarded int': {'hasOnboarded': 1},
    };

    var index = 0;
    for (final entry in invalidCases.entries) {
      final file = await _writeValidBackup(
        tempDir,
        'invalid-settings-' + (index++).toString() + '.sqlite',
      );
      await _mutateLegacy(file, 47, (db) async {
        final settings = Map<String, dynamic>.from(validSettings)
          ..addAll(entry.value);
        final encoded = jsonEncode(settings).replaceAll("'", "''");
        await db.customStatement(
          "UPDATE app_settings SET settings_j_s_o_n = '$encoded' "
          'WHERE settings_pk = 0',
        );
      });
      var closeCalled = false;
      final service = NativeDatabaseRestoreService(
        databaseDirectory: tempDir,
        closeActiveDatabase: () async {
          closeCalled = true;
          await active.close();
        },
      );

      final result = await service.restore(await file.readAsBytes());

      expect(result.ok, isFalse, reason: entry.key);
      expect(result.failure, DatabaseRestoreError.invalidSettings,
          reason: entry.key);
      expect(closeCalled, isFalse, reason: entry.key);
      expect(await activeFile.readAsBytes(), originalBytes, reason: entry.key);
    }
    expect(await _recoveryFiles(tempDir), isEmpty);
    await active.close();
  });

  test('database restore exception text is generic', () {
    const exception = DatabaseRestoreException(DatabaseRestoreError.notSqlite);
    expect(exception.toString(), 'Database restore failed (notSqlite)');
  });
}
