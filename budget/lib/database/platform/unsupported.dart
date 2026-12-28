// unsupported.dart
export 'package:budget/database/database_restore_result.dart';
import 'dart:typed_data';
import 'package:budget/database/tables.dart';

Future<FinanceDatabase> constructDb(String dbName,
        {Uint8List? initialDataWeb}) =>
    throw UnimplementedError();

Future<DBFileInfo> getCurrentDBFileInfo() => throw UnimplementedError();

Future<DatabaseRestoreResult> restoreNativeDatabase(Uint8List dataStore,
        {Future<void> Function()? beforeCommit}) =>
    Future.value(const DatabaseRestoreResult.failure(
        DatabaseRestoreError.unsupportedPlatform));

Future overwriteDefaultDB(Uint8List dataStore) => throw UnimplementedError();
