import 'package:drift/drift.dart';

/// The schema version understood by this build.
///
/// It matches the official v49 schema plus the fork's nullable foreign
/// expense columns.
const int repairedSchemaVersion = 50;

class FinanceSchemaException implements Exception {
  final String message;

  FinanceSchemaException(this.message);

  @override
  String toString() => message;
}

/// Columns added by the official schema after the fork's v47 schema.
const Map<String, Map<String, String>> officialAddedColumns = {
  'wallets': {
    'archived': 'INTEGER NOT NULL DEFAULT (0) CHECK ("archived" IN (0, 1))',
    'emoji_icon_name': 'TEXT NULL',
  },
  'categories': {
    'archived': 'INTEGER NOT NULL DEFAULT (0) CHECK ("archived" IN (0, 1))',
  },
  'associated_titles': {
    'archived': 'INTEGER NOT NULL DEFAULT (0) CHECK ("archived" IN (0, 1))',
  },
  'scanner_templates': {
    'default_title': 'TEXT NULL DEFAULT (NULL)',
  },
};

const Map<String, String> officialAddedTableDdl = {
  'tags':
      'CREATE TABLE IF NOT EXISTS "tags" ("date_created" INTEGER NOT NULL, "date_time_modified" INTEGER NULL, "order" INTEGER NOT NULL, "archived" INTEGER NOT NULL DEFAULT 0 CHECK ("archived" IN (0, 1)), "name" TEXT NOT NULL, "colour" TEXT NULL, "icon_name" TEXT NULL, "emoji_icon_name" TEXT NULL, "tag_pk" TEXT NOT NULL, PRIMARY KEY ("tag_pk"))',
  'transaction_to_tag_links':
      'CREATE TABLE IF NOT EXISTS "transaction_to_tag_links" ("transaction_pk" TEXT NULL REFERENCES transactions (transaction_pk), "tag_pk" TEXT NULL REFERENCES tags (tag_pk), PRIMARY KEY ("transaction_pk", "tag_pk"))',
};

/// Nullable foreign-expense columns added by the fork at v47.
const Map<String, String> foreignExpenseColumnDefinitions = {
  'foreign_amount': 'REAL NULL',
  'foreign_currency': 'TEXT NULL',
  'exchange_wallet_currency': 'TEXT NULL',
  'exchange_quote_amount': 'REAL NULL',
  'exchange_rate': 'REAL NULL',
  'exchange_rate_captured_at': 'INTEGER NULL',
  'exchange_rate_date': 'TEXT NULL',
  'exchange_confirmed_at': 'INTEGER NULL',
};

/// Complete official schema (v49) used to validate the repaired schema.
const Map<String, List<String>> officialRequiredColumns = {
  'app_settings': ['settings_pk', 'settings_j_s_o_n', 'date_updated'],
  'associated_titles': [
    'associated_title_pk',
    'category_fk',
    'title',
    'date_created',
    'date_time_modified',
    'order',
    'is_exact_match',
    'archived',
  ],
  'budgets': [
    'budget_pk',
    'name',
    'amount',
    'colour',
    'start_date',
    'end_date',
    'wallet_fks',
    'category_fks',
    'category_fks_exclude',
    'income',
    'archived',
    'added_transactions_only',
    'period_length',
    'reoccurrence',
    'date_created',
    'date_time_modified',
    'pinned',
    'order',
    'wallet_fk',
    'budget_transaction_filters',
    'member_transaction_filters',
    'shared_key',
    'shared_owner_member',
    'shared_date_updated',
    'shared_members',
    'shared_all_members_ever',
    'is_absolute_spending_limit',
  ],
  'categories': [
    'category_pk',
    'name',
    'colour',
    'icon_name',
    'emoji_icon_name',
    'date_created',
    'date_time_modified',
    'order',
    'income',
    'method_added',
    'main_category_pk',
    'archived',
  ],
  'category_budget_limits': [
    'category_limit_pk',
    'category_fk',
    'budget_fk',
    'amount',
    'date_time_modified',
    'wallet_fk',
  ],
  'delete_logs': ['delete_log_pk', 'entry_pk', 'type', 'date_time_modified'],
  'objectives': [
    'objective_pk',
    'type',
    'name',
    'amount',
    'order',
    'colour',
    'date_created',
    'end_date',
    'date_time_modified',
    'icon_name',
    'emoji_icon_name',
    'income',
    'pinned',
    'archived',
    'wallet_fk',
  ],
  'scanner_templates': [
    'scanner_template_pk',
    'date_created',
    'date_time_modified',
    'template_name',
    'contains',
    'title_transaction_before',
    'title_transaction_after',
    'amount_transaction_before',
    'amount_transaction_after',
    'default_category_fk',
    'wallet_fk',
    'ignore',
    'default_title',
  ],
  'tags': [
    'date_created',
    'date_time_modified',
    'order',
    'archived',
    'name',
    'colour',
    'icon_name',
    'emoji_icon_name',
    'tag_pk',
  ],
  'transaction_to_tag_links': ['transaction_pk', 'tag_pk'],
  'transactions': [
    'transaction_pk',
    'paired_transaction_fk',
    'name',
    'amount',
    'note',
    'category_fk',
    'sub_category_fk',
    'wallet_fk',
    'date_created',
    'date_time_modified',
    'original_date_due',
    'income',
    'period_length',
    'reoccurrence',
    'end_date',
    'upcoming_transaction_notification',
    'type',
    'paid',
    'created_another_future_transaction',
    'skip_paid',
    'method_added',
    'transaction_owner_email',
    'transaction_original_owner_email',
    'shared_key',
    'shared_old_key',
    'shared_status',
    'shared_date_updated',
    'shared_reference_budget_pk',
    'objective_fk',
    'objective_loan_fk',
    'budget_fks_exclude',
  ],
  'wallets': [
    'wallet_pk',
    'name',
    'colour',
    'icon_name',
    'date_created',
    'date_time_modified',
    'order',
    'currency',
    'currency_format',
    'decimals',
    'home_page_widget_display',
    'archived',
    'emoji_icon_name',
  ],
};

class _SchemaShape {
  final Map<String, Map<String, Map<String, Object?>>> columns;
  final List<String> issues;

  _SchemaShape(this.columns, this.issues);

  Map<String, Object?>? table(String name) => columns[name];

  bool _hasColumn(String table, String column) =>
      columns[table]?.containsKey(column) ?? false;

  List<String> get _fxPresent => foreignExpenseColumnDefinitions.keys
      .where((column) => _hasColumn('transactions', column))
      .toList();

  bool get hasAllFx =>
      _fxPresent.length == foreignExpenseColumnDefinitions.length;

  bool get hasNoFx => _fxPresent.isEmpty;

  List<bool> get _officialPresence {
    final present = <bool>[];
    for (final entry in officialAddedColumns.entries) {
      for (final column in entry.value.keys) {
        present.add(_hasColumn(entry.key, column));
      }
    }
    for (final table in officialAddedTableDdl.keys) {
      present.add(columns.containsKey(table));
    }
    return present;
  }

  bool get hasAllOfficialAdditions => _officialPresence.every((value) => value);

  bool get hasNoOfficialAdditions => !_officialPresence.any((value) => value);

  List<String> officialSchemaProblems({bool ignoreAdded = false}) {
    final problems = <String>[];
    for (final entry in officialRequiredColumns.entries) {
      if (ignoreAdded && officialAddedTableDdl.containsKey(entry.key)) {
        continue;
      }
      final tableColumns = columns[entry.key];
      if (tableColumns == null) {
        problems.add('missing table ${entry.key}');
        continue;
      }
      for (final column in entry.value) {
        if (ignoreAdded && _isOfficialAdded(entry.key, column)) continue;
        if (!tableColumns.containsKey(column)) {
          problems.add('missing column ${entry.key}.$column');
        }
      }
    }
    return problems;
  }

  List<String> get fxProblems {
    final problems = <String>[];
    final transactionColumns = columns['transactions'];
    if (transactionColumns == null) return ['missing table transactions'];
    for (final entry in foreignExpenseColumnDefinitions.entries) {
      final column = transactionColumns[entry.key];
      if (column == null) {
        problems.add('missing column transactions.${entry.key}');
      } else if ((column['notnull'] as int? ?? 0) != 0) {
        problems.add('column transactions.${entry.key} must be nullable');
      }
    }
    return problems;
  }
}

bool _isOfficialAdded(String table, String column) {
  if (officialAddedColumns[table]?.containsKey(column) ?? false) return true;
  if (table == 'tags' || table == 'transaction_to_tag_links') {
    return officialAddedTableDdl.containsKey(table);
  }
  return false;
}

Future<_SchemaShape> _inspectSchema(GeneratedDatabase db) async {
  final tableRows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  final tableNames = tableRows
      .map((row) => row.data['name'])
      .whereType<String>()
      .toList(growable: false);
  final columns = <String, Map<String, Map<String, Object?>>>{};
  for (final table in tableNames) {
    final escaped = table.replaceAll('"', '""');
    final rows =
        await db.customSelect('PRAGMA table_info("$escaped")').get();
    columns[table] = {
      for (final row in rows)
        row.data['name'] as String: Map<String, Object?>.from(row.data),
    };
  }

  final issues = <String>[];
  for (final entry in officialAddedColumns.entries) {
    final tableColumns = columns[entry.key];
    if (tableColumns == null) continue;
    // Columns are additive, so only verify that any present official table
    // still has the base schema needed by the migration.
    for (final column in officialRequiredColumns[entry.key] ?? const <String>[]) {
      if (_isOfficialAdded(entry.key, column)) continue;
      if (!tableColumns.containsKey(column)) {
        issues.add('incomplete table ${entry.key}: missing column $column');
      }
    }
  }
  for (final entry in officialAddedTableDdl.entries) {
    final tableColumns = columns[entry.key];
    if (tableColumns == null) continue;
    for (final column in officialRequiredColumns[entry.key] ?? const <String>[]) {
      if (!tableColumns.containsKey(column)) {
        issues.add('incomplete table ${entry.key}: missing column $column');
      }
    }
  }
  return _SchemaShape(columns, issues);
}

Future<void> _requireUpgradeVersion(int from) async {
  if (from < 1) {
    throw FinanceSchemaException(
        'Unsupported finance database version $from');
  }
  if (from > repairedSchemaVersion) {
    throw FinanceSchemaException(
        'Database schema version $from is newer than supported version $repairedSchemaVersion');
  }
  if (from == repairedSchemaVersion) {
    throw FinanceSchemaException(
        'Database schema version $from cannot be upgraded');
  }
  if (from == 48) {
    throw FinanceSchemaException(
        'Unknown finance database version $from');
  }
}

/// Reject unsupported, corrupted or future databases before migrations write.
Future<void> validateFinanceUpgradeSource(
    GeneratedDatabase db, int from) async {
  await _requireUpgradeVersion(from);
  if (from <= 46) return;

  final shape = await _inspectSchema(db);
  if (shape.issues.isNotEmpty) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: ${shape.issues.join(', ')}');
  }
  if (!shape.hasAllFx && !shape.hasNoFx) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: partial foreign-expense columns');
  }

  if (from == 47) {
    if (shape.hasAllFx) {
      final baseProblems =
          shape.officialSchemaProblems(ignoreAdded: true);
      if (baseProblems.isNotEmpty) {
        throw FinanceSchemaException(
            'Unsupported finance database schema: ${baseProblems.join(', ')}');
      }
      return;
    }
    if (shape.hasNoFx && shape.hasAllOfficialAdditions) {
      final officialProblems = shape.officialSchemaProblems();
      if (officialProblems.isEmpty) return;
      throw FinanceSchemaException(
          'Unsupported finance database schema: ${officialProblems.join(', ')}');
    }
    throw FinanceSchemaException(
        'Unsupported finance database schema for version 47');
  }

  // from == 49 (48 and future versions were rejected above).
  if (shape.hasAllOfficialAdditions && shape.officialSchemaProblems().isEmpty) {
    return;
  }
  final problems = shape.officialSchemaProblems();
  throw FinanceSchemaException(
      'Unsupported finance database schema for version $from: ${problems.isEmpty ? 'official schema markers are missing' : problems.join(', ')}');
}

Future<void> _addMissingForeignExpenseColumns(GeneratedDatabase db) async {
  for (final entry in foreignExpenseColumnDefinitions.entries) {
    await db.customStatement(
        'ALTER TABLE "transactions" ADD COLUMN "${entry.key}" ${entry.value}');
  }
}

Future<void> _ensureOfficialSchemaAdditions(GeneratedDatabase db) async {
  final shape = await _inspectSchema(db);
  if (shape.issues.isNotEmpty) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: ${shape.issues.join(', ')}');
  }
  for (final entry in officialAddedColumns.entries) {
    for (final column in entry.value.entries) {
      if (shape.columns[entry.key]?.containsKey(column.key) ?? false) continue;
      await db.customStatement(
          'ALTER TABLE "${entry.key}" ADD COLUMN "${column.key}" ${column.value}');
    }
  }
  for (final entry in officialAddedTableDdl.entries) {
    if (shape.columns.containsKey(entry.key)) continue;
    await db.customStatement(entry.value);
  }
  final updated = await _inspectSchema(db);
  if (updated.issues.isNotEmpty) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: ${updated.issues.join(', ')}');
  }
  if (!updated.hasAllOfficialAdditions) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: official schema markers are still missing');
  }
}

Future<void> validateRepairedSchemaShape(GeneratedDatabase db) async {
  final shape = await _inspectSchema(db);
  final problems = <String>[...shape.issues, ...shape.fxProblems];
  for (final entry in officialAddedColumns.entries) {
    for (final column in entry.value.keys) {
      if (!(shape.columns[entry.key]?.containsKey(column) ?? false)) {
        problems.add('missing column ${entry.key}.$column');
      }
    }
  }
  for (final table in officialAddedTableDdl.keys) {
    if (!shape.columns.containsKey(table)) {
      problems.add('missing table $table');
    }
  }
  if (problems.isNotEmpty) {
    throw FinanceSchemaException(
        'Finance database schema repair incomplete: ${problems.join(', ')}');
  }
}

/// Validates the complete v50 shape. Called by FinanceDatabase on every open.
Future<void> validateFinanceDatabaseSchema(GeneratedDatabase db) async {
  final shape = await _inspectSchema(db);
  final problems = <String>[...shape.issues, ...shape.officialSchemaProblems()];
  if (!shape.columns.containsKey('tags')) {
    problems.add('missing table tags');
  }
  if (!shape.columns.containsKey('transaction_to_tag_links')) {
    problems.add('missing table transaction_to_tag_links');
  }
  problems.addAll(shape.fxProblems);
  if (problems.isNotEmpty) {
    throw FinanceSchemaException(
        'Finance database schema is not compatible: ${problems.join(', ')}');
  }
}

/// Repairs a legacy/v47/v49 database to the v50 schema atomically.
///
/// Existing official tables and columns are left untouched; only missing
/// nullable foreign-expense columns and missing official additions are added.
Future<void> repairFinanceDatabaseToV50(GeneratedDatabase db) async {
  final shape = await _inspectSchema(db);
  if (shape.issues.isNotEmpty) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: ${shape.issues.join(', ')}');
  }
  if (!shape.hasAllFx && !shape.hasNoFx) {
    throw FinanceSchemaException(
        'Unsupported finance database schema: partial foreign-expense columns');
  }
  if (shape.hasNoFx) {
    final officialProblems = shape.officialSchemaProblems();
    if (officialProblems.isNotEmpty || !shape.hasAllOfficialAdditions) {
      throw FinanceSchemaException(
          'Unsupported finance database schema for foreign-expense repair: ${officialProblems.isEmpty ? 'official schema markers are missing' : officialProblems.join(', ')}');
    }
  } else {
    final baseProblems = shape.officialSchemaProblems(ignoreAdded: true);
    if (baseProblems.isNotEmpty) {
      throw FinanceSchemaException(
          'Unsupported finance database schema: ${baseProblems.join(', ')}');
    }
  }

  await db.transaction(() async {
    if (shape.hasNoFx) {
      await _addMissingForeignExpenseColumns(db);
    }
    await _ensureOfficialSchemaAdditions(db);
    await validateRepairedSchemaShape(db);
  });
}
