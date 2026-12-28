import 'package:budget/database/tables.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/transferBalance.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

TransactionWallet _wallet(String pk, String name, String currency, int order) {
  return TransactionWallet(
    walletPk: pk,
    name: name,
    dateCreated: DateTime(2026, 1, 1),
    order: order,
    currency: currency,
    decimals: 2,
  );
}

TransferBalanceTransactionPlan _plan({
  required TransactionWallet left,
  required TransactionWallet right,
  required double enteredAmount,
  String note = 'transfer note',
  String? objectiveLoanPk,
  DateTime? date,
}) {
  final amounts = planTransferBalanceAmounts(
    enteredAmount: enteredAmount,
    inputCurrency: 'usd',
    fromCurrency: left.currency,
    toCurrency: right.currency,
    settings: appStateSettings,
  ).amounts!;
  return TransferBalanceTransactionPlan(
    leftWallet: left,
    rightWallet: right,
    amounts: amounts,
    leftTitle: 'left title',
    rightTitle: 'right title',
    note: note,
    dateTime: date ?? DateTime(2026, 12, 29, 10, 15),
    objectiveLoanPk: objectiveLoanPk,
  );
}

Future<FinanceDatabase> _openDatabase() async {
  final db = FinanceDatabase(NativeDatabase.memory());
  await db.customSelect('SELECT 1').get();
  await db.into(db.wallets).insert(_wallet('wallet-bank', 'Bank', 'usd', 0));
  await db.into(db.wallets).insert(_wallet('wallet-cash', 'Cash', 'usd', 1));
  return db;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    defaults = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = Map<String, dynamic>.from(defaults);
    appStateSettings['selectedWalletPk'] = 'wallet-bank';
  });

  test('cash withdrawal is a paired category-0 transfer excluded from spending',
      () async {
    final db = await _openDatabase();
    try {
      final left = await db.getWalletInstance('wallet-bank');
      final right = await db.getWalletInstance('wallet-cash');
      final date = DateTime(2026, 12, 29, 10, 15);
      final plan = _plan(
        left: left,
        right: right,
        enteredAmount: 100,
        note: 'cash withdrawal note',
        date: date,
      );
      final inserted = await db.createTransferBalanceTransactions(
        plan.buildRightTransaction(),
        plan.buildLeftTransaction(),
      );
      expect(inserted, hasLength(2));

      final ordered = await db
          .customSelect(
            'SELECT transaction_pk, wallet_fk FROM transactions '
            'ORDER BY rowid ASC',
          )
          .get();
      expect(ordered.map((row) => row.data['wallet_fk']),
          ['wallet-cash', 'wallet-bank']);

      final rows = await db.select(db.transactions).get();
      final rightRow = rows.singleWhere((row) => row.walletFk == 'wallet-cash');
      final leftRow = rows.singleWhere((row) => row.walletFk == 'wallet-bank');

      expect(rightRow.amount, 100);
      expect(leftRow.amount, -100);
      expect(rightRow.categoryFk, '0');
      expect(leftRow.categoryFk, '0');
      expect(rightRow.paid, isTrue);
      expect(leftRow.paid, isTrue);
      expect(rightRow.income, isTrue);
      expect(leftRow.income, isFalse);
      expect(rightRow.pairedTransactionFk, isNull);
      expect(leftRow.pairedTransactionFk, rightRow.transactionPk);
      expect(rightRow.name, 'right title');
      expect(leftRow.name, 'left title');
      expect(rightRow.note, 'cash withdrawal note');
      expect(leftRow.note, 'cash withdrawal note');
      expect(rightRow.dateCreated.year, date.year);
      expect(rightRow.dateCreated.month, date.month);
      expect(rightRow.dateCreated.day, date.day);
      expect(rightRow.dateCreated.hour, date.hour);
      expect(rightRow.dateCreated.minute, date.minute);
      expect(rightRow.dateCreated.second, 31);
      expect(leftRow.dateCreated.year, date.year);
      expect(leftRow.dateCreated.month, date.month);
      expect(leftRow.dateCreated.day, date.day);
      expect(leftRow.dateCreated.hour, date.hour);
      expect(leftRow.dateCreated.minute, date.minute);
      expect(leftRow.dateCreated.second, 30);

      expect(await db.watchTotalOfWalletNoConversion('wallet-cash').first, 100);
      expect(
          await db.watchTotalOfWalletNoConversion('wallet-bank').first, -100);

      final wallets = await db.select(db.wallets).get();
      final allWallets = AllWallets(
        list: wallets,
        indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
      );
      final expenseReport = await db
          .watchTotalWithCountOfWallet(
            allWallets: allWallets,
            isIncome: false,
            onlyIncomeAndExpense: true,
          )
          .first;
      expect(expenseReport?.total, 0);
      expect(expenseReport?.count, 0);
      final incomeReport = await db
          .watchTotalWithCountOfWallet(
            allWallets: allWallets,
            isIncome: true,
            onlyIncomeAndExpense: true,
          )
          .first;
      expect(incomeReport?.total, 0);
      expect(incomeReport?.count, 0);
    } finally {
      await db.close();
    }
  });

  test('linked loan stays only on the source row in forward and reverse',
      () async {
    final db = await _openDatabase();
    try {
      await db.into(db.objectives).insert(Objective(
            objectivePk: 'loan-1',
            type: ObjectiveType.loan,
            name: 'Loan',
            amount: 100,
            order: 0,
            dateCreated: DateTime(2026, 1, 1),
            income: true,
            pinned: true,
            archived: false,
            walletFk: 'wallet-bank',
          ));
      final left = await db.getWalletInstance('wallet-bank');
      final right = await db.getWalletInstance('wallet-cash');

      final forward = _plan(
        left: left,
        right: right,
        enteredAmount: 100,
        note: 'forward',
        objectiveLoanPk: 'loan-1',
      );
      await db.createTransferBalanceTransactions(
        forward.buildRightTransaction(),
        forward.buildLeftTransaction(),
      );
      final reverse = _plan(
        left: left,
        right: right,
        enteredAmount: -40,
        note: 'reverse',
        objectiveLoanPk: 'loan-1',
      );
      await db.createTransferBalanceTransactions(
        reverse.buildRightTransaction(),
        reverse.buildLeftTransaction(),
      );

      final rows = await db.select(db.transactions).get();
      final forwardRight =
          rows.singleWhere((row) => row.note == 'forward' && row.amount > 0);
      final forwardLeft =
          rows.singleWhere((row) => row.note == 'forward' && row.amount < 0);
      final reverseRight =
          rows.singleWhere((row) => row.note == 'reverse' && row.amount < 0);
      final reverseLeft =
          rows.singleWhere((row) => row.note == 'reverse' && row.amount > 0);

      expect(forwardRight.walletFk, 'wallet-cash');
      expect(forwardRight.objectiveLoanFk, isNull);
      expect(forwardLeft.walletFk, 'wallet-bank');
      expect(forwardLeft.objectiveLoanFk, 'loan-1');
      expect(reverseRight.walletFk, 'wallet-cash');
      expect(reverseRight.objectiveLoanFk, isNull);
      expect(reverseLeft.walletFk, 'wallet-bank');
      expect(reverseLeft.objectiveLoanFk, 'loan-1');
      expect(reverseLeft.amount, 40);
      expect(reverseRight.amount, -40);
      expect(forwardLeft.pairedTransactionFk, forwardRight.transactionPk);
      expect(reverseLeft.pairedTransactionFk, reverseRight.transactionPk);
      expect(forwardRight.pairedTransactionFk, isNull);
      expect(reverseRight.pairedTransactionFk, isNull);
    } finally {
      await db.close();
    }
  });

  test('a second insert failure rolls back the first row and category',
      () async {
    final db = await _openDatabase();
    try {
      await db.customStatement(
        'CREATE TRIGGER fail_left_transfer BEFORE INSERT ON transactions '
        "WHEN NEW.wallet_fk = 'wallet-bank' "
        "BEGIN SELECT RAISE(ABORT, 'left blocked'); END",
      );
      final left = await db.getWalletInstance('wallet-bank');
      final right = await db.getWalletInstance('wallet-cash');
      final plan = _plan(left: left, right: right, enteredAmount: 100);

      await expectLater(
        db.createTransferBalanceTransactions(
          plan.buildRightTransaction(),
          plan.buildLeftTransaction(),
        ),
        throwsA(anything),
      );
      expect(await db.select(db.transactions).get(), isEmpty);
      expect(await db.getCategoryInstanceOrNull('0'), isNull);

      await db.customStatement('DROP TRIGGER fail_left_transfer');
      final retry = await db.createTransferBalanceTransactions(
        plan.buildRightTransaction(),
        plan.buildLeftTransaction(),
      );
      expect(retry, hasLength(2));
      expect(await db.select(db.transactions).get(), hasLength(2));
    } finally {
      await db.close();
    }
  });
}
