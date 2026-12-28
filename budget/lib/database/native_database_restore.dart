import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:drift/drift.dart' show Constant;
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

export 'package:budget/database/database_restore_result.dart';

const Set<int> _allowedSchemaVersions = {45, 46, 47, 49, 50};

const Set<String> _requiredTables = {
  'wallets',
  'categories',
  'transactions',
  'budgets',
  'category_budget_limits',
  'associated_titles',
  'app_settings',
  'scanner_templates',
  'delete_logs',
  'objectives',
};

const Set<String> _allowedTables = {
  ..._requiredTables,
  'tags',
  'transaction_to_tag_links',
};

const List<String> _sidecarSuffixes = ['-wal', '-shm', '-journal'];
const List<int> _sqliteHeader = [
  0x53,
  0x51,
  0x4c,
  0x69,
  0x74,
  0x65,
  0x20,
  0x66,
  0x6f,
  0x72,
  0x6d,
  0x61,
  0x74,
  0x20,
  0x33,
  0x00,
];

bool _hasSqliteHeaderBytes(List<int> bytes) {
  if (bytes.length < _sqliteHeader.length) return false;
  for (var i = 0; i < _sqliteHeader.length; i++) {
    if (bytes[i] != _sqliteHeader[i]) return false;
  }
  return true;
}

bool _isStringList(dynamic value) =>
    value is List && value.every((item) => item is String);

bool _isValidAnimationSpeed(dynamic value) {
  if (value is num) return value.isFinite && value > 0;
  if (value is String) {
    final parsed = double.tryParse(value);
    return parsed != null && parsed.isFinite && parsed > 0;
  }
  return false;
}

bool _areCriticalSettingsValid(Map<String, dynamic> settings) {
  bool supplied(String key) => settings.containsKey(key);
  if (supplied('animationSpeed') &&
      !_isValidAnimationSpeed(settings['animationSpeed'])) {
    return false;
  }
  if (supplied('numLogins') && settings['numLogins'] is! int) return false;
  if (supplied('homePageOrder') && !_isStringList(settings['homePageOrder'])) {
    return false;
  }
  if (supplied('homePageOrderFullScreen') &&
      !_isStringList(settings['homePageOrderFullScreen'])) {
    return false;
  }
  if (supplied('selectedWalletPk') && settings['selectedWalletPk'] is! String) {
    return false;
  }
  if (supplied('hasOnboarded') && settings['hasOnboarded'] is! bool) {
    return false;
  }
  return true;
}

class NativeDatabaseRestoreService {
  NativeDatabaseRestoreService({
    required this.databaseDirectory,
    required this.closeActiveDatabase,
    this.databaseFileName = 'db.sqlite',
    this.recoveryFileName,
    this.markSettingsPending = false,
    this.beforeCommit,
    this.isCancelled,
  });

  final bool markSettingsPending;
  final Directory databaseDirectory;
  final Future<void> Function() closeActiveDatabase;
  final String databaseFileName;
  final String? recoveryFileName;
  final Future<void> Function()? beforeCommit;
  final bool Function()? isCancelled;

  static bool _restoreInProgress = false;
  static int _fileSequence = 0;

  Future<DatabaseRestoreResult> restore(Uint8List candidateBytes) async {
    if (_restoreInProgress) {
      return const DatabaseRestoreResult.failure(DatabaseRestoreError.busy);
    }
    _restoreInProgress = true;

    File? stagedFile;
    var activeClosed = false;
    try {
      if (isCancelled?.call() == true) {
        return const DatabaseRestoreResult.failure(
            DatabaseRestoreError.cancelled);
      }

      final headerFailure = _validateCandidateHeader(candidateBytes);
      if (headerFailure != null) {
        return DatabaseRestoreResult.failure(headerFailure);
      }

      if (!await databaseDirectory.exists()) {
        await databaseDirectory.create(recursive: true);
      }

      final activeFile = File(p.join(databaseDirectory.path, databaseFileName));
      final stagedPath = '${_uniqueFilePath('.$databaseFileName.restore')}.tmp';
      stagedFile = File(stagedPath);
      await _deleteFileAndSidecars(stagedPath);

      try {
        await stagedFile.writeAsBytes(candidateBytes, flush: true);
      } catch (_) {
        return const DatabaseRestoreResult.failure(
            DatabaseRestoreError.commitFailed);
      }

      final dryRunFailure = await _validateAndDryRunStaged(stagedFile);
      if (dryRunFailure != null) {
        return DatabaseRestoreResult.failure(dryRunFailure);
      }

      final stagedPreparation = await _prepareStagedForSwap(stagedFile);
      if (stagedPreparation != null) {
        return DatabaseRestoreResult.failure(stagedPreparation);
      }

      if (isCancelled?.call() == true) {
        return const DatabaseRestoreResult.failure(
            DatabaseRestoreError.cancelled);
      }

      if (beforeCommit != null) {
        try {
          await beforeCommit!();
        } catch (_) {
          return const DatabaseRestoreResult.failure(
              DatabaseRestoreError.commitFailed);
        }
      }

      if (isCancelled?.call() == true) {
        return const DatabaseRestoreResult.failure(
            DatabaseRestoreError.cancelled);
      }

      try {
        await closeActiveDatabase();
        activeClosed = true;
      } catch (_) {
        return const DatabaseRestoreResult.failure(
          DatabaseRestoreError.closeFailed,
          requiresRestart: true,
        );
      }

      final activeSidecars = await _cleanSidecars(
        activeFile.path,
        nonEmptyError: DatabaseRestoreError.activeJournalPresent,
      );
      if (activeSidecars != null) {
        return DatabaseRestoreResult.failure(
          activeSidecars,
          requiresRestart: true,
        );
      }

      if (isCancelled?.call() == true) {
        return const DatabaseRestoreResult.failure(
          DatabaseRestoreError.cancelled,
          requiresRestart: true,
        );
      }

      final recoveryFile = await _nextRecoveryFile();
      final hadActive = await activeFile.exists();
      if (hadActive && !await _copyFileDurably(activeFile, recoveryFile)) {
        return const DatabaseRestoreResult.failure(
          DatabaseRestoreError.snapshotFailed,
          requiresRestart: true,
        );
      }

      if (isCancelled?.call() == true) {
        return const DatabaseRestoreResult.failure(
          DatabaseRestoreError.cancelled,
          requiresRestart: true,
        );
      }

      try {
        await stagedFile.rename(activeFile.path);
      } catch (_) {
        return const DatabaseRestoreResult.failure(
          DatabaseRestoreError.swapFailed,
          requiresRestart: true,
        );
      }

      if (!await _hasSqliteHeader(activeFile)) {
        await _rollbackSwap(activeFile, recoveryFile, hadActive);
        return const DatabaseRestoreResult.failure(
          DatabaseRestoreError.swapFailed,
          requiresRestart: true,
        );
      }

      return const DatabaseRestoreResult.success();
    } catch (_) {
      return DatabaseRestoreResult.failure(
        activeClosed
            ? DatabaseRestoreError.commitFailed
            : DatabaseRestoreError.malformed,
        requiresRestart: activeClosed,
      );
    } finally {
      if (stagedFile != null) {
        await _deleteFileAndSidecars(stagedFile.path);
      }
      _restoreInProgress = false;
    }
  }

  String _uniqueFilePath(String base) {
    final nonce = '${DateTime.now().microsecondsSinceEpoch}-${_fileSequence++}';
    return p.join(databaseDirectory.path, '$base.$nonce');
  }

  Future<File> _nextRecoveryFile() async {
    final base = recoveryFileName ?? '$databaseFileName.recovery';
    while (true) {
      final candidate = File(_uniqueFilePath(base));
      if (!await candidate.exists()) return candidate;
    }
  }

  DatabaseRestoreError? _validateCandidateHeader(Uint8List bytes) {
    if (bytes.isEmpty) return DatabaseRestoreError.emptyFile;
    if (bytes.length < 16 || !_hasSqliteHeaderBytes(bytes)) {
      return DatabaseRestoreError.notSqlite;
    }
    if (bytes.length < 100) return DatabaseRestoreError.malformed;
    final pageSize = (bytes[16] << 8) | bytes[17];
    if (pageSize != 1 &&
        (pageSize < 512 ||
            pageSize > 32768 ||
            (pageSize & (pageSize - 1)) != 0)) {
      return DatabaseRestoreError.malformed;
    }
    return null;
  }

  Future<DatabaseRestoreError?> _validateAndDryRunStaged(
      File stagedFile) async {
    final capture = _RawValidationCapture();
    final executor = NativeDatabase(
      stagedFile,
      setup: (raw) {
        capture.run(raw);
        if (capture.failure != null) {
          throw const _RawValidationAbort();
        }
      },
    );
    final db = FinanceDatabase(executor);
    DatabaseRestoreError? failure;
    try {
      await db.customSelect('SELECT 1').get();
      if (capture.failure != null) {
        throw _RestoreAbort(capture.failure!);
      }
      if (!capture.validated) {
        throw const _RestoreAbort(DatabaseRestoreError.malformed);
      }

      await db.getAllWallets();
      await db.getAllTransactionsWithCategoryWalletBudgetObjectiveSubCategory(
          (transactions) => const Constant(true));

      final integrityRows =
          await db.customSelect('PRAGMA integrity_check').get();
      if (integrityRows.length != 1 ||
          '${integrityRows.single.data.values.first}'.toLowerCase() != 'ok') {
        throw const _RestoreAbort(DatabaseRestoreError.integrityFailed);
      }
      final foreignKeyRows =
          await db.customSelect('PRAGMA foreign_key_check').get();
      if (foreignKeyRows.isNotEmpty) {
        throw const _RestoreAbort(DatabaseRestoreError.integrityFailed);
      }

      final versionRows = await db.customSelect('PRAGMA user_version').get();
      final migratedVersion =
          versionRows.isEmpty ? null : versionRows.single.data.values.first;
      if (migratedVersion is! int || migratedVersion != schemaVersionGlobal) {
        throw const _RestoreAbort(DatabaseRestoreError.dryRunFailed);
      }

      // This marker travels with the atomic rename, even if Android kills
      // the process before preferences can be saved.
      if (markSettingsPending) {
        await db
            .customStatement('CREATE TABLE pending_local_restore (id INTEGER)');
      }
      await db.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
      final journalModeRows =
          await db.customSelect('PRAGMA journal_mode = DELETE').get();
      if (journalModeRows.length != 1 ||
          '${journalModeRows.single.data.values.first}'.toLowerCase() !=
              'delete') {
        throw const _RestoreAbort(DatabaseRestoreError.dryRunFailed);
      }
    } on _RestoreAbort catch (abort) {
      failure = abort.error;
    } on _RawValidationAbort {
      failure = capture.failure ?? DatabaseRestoreError.malformed;
    } catch (_) {
      failure = capture.failure ??
          (capture.validated
              ? DatabaseRestoreError.dryRunFailed
              : DatabaseRestoreError.malformed);
    }

    try {
      await db.close();
    } catch (_) {
      failure ??= DatabaseRestoreError.dryRunFailed;
    }
    return failure;
  }

  Future<DatabaseRestoreError?> _prepareStagedForSwap(File stagedFile) async {
    try {
      if (!await stagedFile.exists() || await stagedFile.length() == 0) {
        return DatabaseRestoreError.dryRunFailed;
      }
      return await _cleanSidecars(
        stagedFile.path,
        nonEmptyError: DatabaseRestoreError.dryRunFailed,
      );
    } catch (_) {
      return DatabaseRestoreError.dryRunFailed;
    }
  }

  Future<DatabaseRestoreError?> _cleanSidecars(
    String basePath, {
    required DatabaseRestoreError nonEmptyError,
  }) async {
    try {
      for (final suffix in _sidecarSuffixes) {
        final sidecar = File('$basePath$suffix');
        if (await sidecar.exists()) {
          if (await sidecar.length() > 0) return nonEmptyError;
          await sidecar.delete();
        }
      }
      return null;
    } catch (_) {
      return nonEmptyError;
    }
  }

  Future<bool> _copyFileDurably(File source, File destination) async {
    final temp = File('${destination.path}.tmp');
    RandomAccessFile? input;
    RandomAccessFile? output;
    try {
      if (await temp.exists()) await temp.delete();
      input = await source.open();
      output = await temp.open(mode: FileMode.writeOnly);
      while (true) {
        final chunk = await input.read(64 * 1024);
        if (chunk.isEmpty) break;
        await output.writeFrom(chunk);
      }
      await output.flush();
      await output.close();
      output = null;
      await input.close();
      input = null;

      if (!await temp.exists() ||
          await temp.length() != await source.length()) {
        return false;
      }
      await temp.rename(destination.path);
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        await output?.close();
      } catch (_) {}
      try {
        await input?.close();
      } catch (_) {}
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {}
    }
  }

  Future<void> _rollbackSwap(
      File activeFile, File recoveryFile, bool hadActive) async {
    final rollbackTemp = File('${activeFile.path}.rollback-tmp');
    try {
      if (!hadActive) {
        if (await activeFile.exists()) await activeFile.delete();
        return;
      }
      if (!await recoveryFile.exists()) return;
      if (await rollbackTemp.exists()) await rollbackTemp.delete();
      if (!await _copyFileDurably(recoveryFile, rollbackTemp)) return;
      await rollbackTemp.rename(activeFile.path);
    } catch (_) {
      try {
        if (await rollbackTemp.exists()) await rollbackTemp.delete();
      } catch (_) {}
    }
  }

  Future<bool> _hasSqliteHeader(File file) async {
    RandomAccessFile? raf;
    try {
      if (!await file.exists() || await file.length() < 100) return false;
      raf = await file.open();
      return _hasSqliteHeaderBytes(await raf.read(16));
    } catch (_) {
      return false;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
  }

  Future<void> _deleteFileAndSidecars(String path) async {
    for (final candidate in [
      path,
      for (final suffix in _sidecarSuffixes) '$path$suffix',
    ]) {
      try {
        final file = File(candidate);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}

class _RestoreAbort implements Exception {
  const _RestoreAbort(this.error);
  final DatabaseRestoreError error;
}

class _RawValidationAbort implements Exception {
  const _RawValidationAbort();
}

class _RawValidationCapture {
  DatabaseRestoreError? failure;
  bool validated = false;

  void run(dynamic raw) {
    try {
      raw.execute('PRAGMA trusted_schema = OFF');

      final dynamic version = raw.userVersion;
      if (version is! int || !_allowedSchemaVersions.contains(version)) {
        failure = DatabaseRestoreError.unsupportedVersion;
        return;
      }

      final dynamic objects = raw.select(
        'SELECT type, name, tbl_name, sql FROM sqlite_master',
      );
      final Set<String> foundTables = {};
      for (final dynamic row in objects) {
        final dynamic type = row['type'];
        final dynamic name = row['name'];
        final dynamic tableName = row['tbl_name'];
        final dynamic sql = row['sql'];
        if (type == 'trigger' || type == 'view') {
          failure = DatabaseRestoreError.unsafeSchema;
          return;
        }
        if (type == 'table') {
          if (name is! String) {
            failure = DatabaseRestoreError.unsafeSchema;
            return;
          }
          if (name.startsWith('sqlite_')) {
            if (name != 'sqlite_sequence') {
              failure = DatabaseRestoreError.unsafeSchema;
              return;
            }
            continue;
          }
          if (!_allowedTables.contains(name)) {
            failure = DatabaseRestoreError.unsafeSchema;
            return;
          }
          if (sql is! String) {
            failure = DatabaseRestoreError.unsafeSchema;
            return;
          }
          final normalized = sql.trimLeft().toUpperCase();
          if (!normalized.startsWith('CREATE TABLE') ||
              normalized.contains('VIRTUAL TABLE')) {
            failure = DatabaseRestoreError.unsafeSchema;
            return;
          }
          foundTables.add(name);
        } else if (type == 'index') {
          if (tableName is! String ||
              (!_allowedTables.contains(tableName) &&
                  tableName != 'sqlite_sequence')) {
            failure = DatabaseRestoreError.unsafeSchema;
            return;
          }
        } else {
          failure = DatabaseRestoreError.unsafeSchema;
          return;
        }
      }
      if (!_requiredTables.every(foundTables.contains)) {
        failure = DatabaseRestoreError.unsafeSchema;
        return;
      }

      final dynamic integrityRows = raw.select('PRAGMA integrity_check');
      if (integrityRows.length != 1) {
        failure = DatabaseRestoreError.integrityFailed;
        return;
      }
      final dynamic integrityValues = integrityRows[0].values;
      if (integrityValues == null ||
          integrityValues.length != 1 ||
          '${integrityValues.first}'.toLowerCase() != 'ok') {
        failure = DatabaseRestoreError.integrityFailed;
        return;
      }

      final dynamic foreignKeyRows = raw.select('PRAGMA foreign_key_check');
      if (foreignKeyRows.length != 0) {
        failure = DatabaseRestoreError.integrityFailed;
        return;
      }

      final dynamic settingsRows = raw.select(
        'SELECT settings_j_s_o_n FROM app_settings WHERE settings_pk = 0',
      );
      if (settingsRows.length != 1) {
        failure = DatabaseRestoreError.invalidSettings;
        return;
      }
      final dynamic rawSettings = settingsRows[0]['settings_j_s_o_n'];
      if (rawSettings is! String) {
        failure = DatabaseRestoreError.invalidSettings;
        return;
      }
      dynamic decoded;
      try {
        decoded = jsonDecode(rawSettings);
      } catch (_) {
        failure = DatabaseRestoreError.invalidSettings;
        return;
      }
      if (decoded is! Map<String, dynamic> ||
          !_areCriticalSettingsValid(decoded)) {
        failure = DatabaseRestoreError.invalidSettings;
        return;
      }

      validated = true;
    } catch (_) {
      failure = DatabaseRestoreError.malformed;
    }
  }
}
