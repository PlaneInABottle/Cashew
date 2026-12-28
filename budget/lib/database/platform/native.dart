// native.dart
export 'package:budget/database/database_restore_result.dart';
import 'package:budget/database/native_database_restore.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:drift/drift.dart';
import 'dart:io';

Future<FinanceDatabase> constructDb(String dbName,
    {Uint8List? initialDataWeb}) async {
  // the LazyDatabase util lets us find the right location for the file async.
  final db = LazyDatabase(() async {
    // put the database file, called db.sqlite here, into the documents folder
    // for your app.
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, dbName + '.sqlite'));
    // return NativeDatabase(file);
    QueryExecutor foregroundExecutor = NativeDatabase(file);
    QueryExecutor backgroundExecutor = NativeDatabase.createInBackground(file);
    return MultiExecutor(read: foregroundExecutor, write: backgroundExecutor);
  });
  return FinanceDatabase(db);
}

Future<DBFileInfo> getCurrentDBFileInfo() async {
  return snapshotDatabase(database, await getApplicationDocumentsDirectory());
}

Future<DBFileInfo> snapshotDatabase(
    FinanceDatabase db, Directory directory) async {
  // Reading the live file directly can miss committed WAL pages.
  final temporary = await directory.createTemp('export-');
  try {
    final file = File(p.join(temporary.path, 'backup.sqlite'));
    await db.customStatement('VACUUM INTO ?', [file.path]);
    final bytes = await file.readAsBytes();
    return DBFileInfo(bytes, Stream<List<int>>.value(bytes));
  } finally {
    await temporary.delete(recursive: true);
  }
}

Future<DatabaseRestoreResult> restoreNativeDatabase(
  Uint8List dataStore, {
  Future<void> Function()? beforeCommit,
}) async {
  final dbFolder = await getApplicationDocumentsDirectory();
  final result = await NativeDatabaseRestoreService(
    databaseDirectory: dbFolder,
    databaseFileName: 'db.sqlite',
    markSettingsPending: Platform.isAndroid,
    closeActiveDatabase: () async {
      await database.close();
    },
    beforeCommit: beforeCommit,
  ).restore(dataStore);
  if (result.ok) {
    // we need to be able to sync with others after the restore
    try {
      await sharedPreferences.setString("dateOfLastSyncedWithClient", "{}");
    } catch (_) {}
  }
  return result;
}

Future overwriteDefaultDB(Uint8List dataStore) async {
  final result = await restoreNativeDatabase(dataStore);
  if (!result.ok) {
    throw DatabaseRestoreException(
      result.failure ?? DatabaseRestoreError.commitFailed,
    );
  }
}
