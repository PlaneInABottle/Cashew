enum DatabaseRestoreError {
  emptyFile,
  notSqlite,
  malformed,
  unsupportedVersion,
  unsafeSchema,
  invalidSettings,
  integrityFailed,
  dryRunFailed,
  busy,
  cancelled,
  commitFailed,
  closeFailed,
  activeJournalPresent,
  snapshotFailed,
  swapFailed,
  unsupportedPlatform,
}

class DatabaseRestoreResult {
  const DatabaseRestoreResult._({
    required this.ok,
    required this.requiresRestart,
    this.failure,
  });

  const DatabaseRestoreResult.success()
      : this._(
          ok: true,
          requiresRestart: true,
        );

  const DatabaseRestoreResult.failure(
    DatabaseRestoreError failure, {
    bool requiresRestart = false,
  }) : this._(
          ok: false,
          requiresRestart: requiresRestart,
          failure: failure,
        );

  final bool ok;
  final bool requiresRestart;
  final DatabaseRestoreError? failure;
}

class DatabaseRestoreException implements Exception {
  const DatabaseRestoreException(this.failure);

  final DatabaseRestoreError failure;

  @override
  String toString() => 'Database restore failed (${failure.name})';
}
