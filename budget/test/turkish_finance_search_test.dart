import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addBudgetPage.dart';
import 'package:budget/pages/budgetPage.dart';
import 'package:budget/pages/objectivesListPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/uploadAttachment.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/exportCSV.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/importCSV.dart';
import 'package:budget/widgets/importDB.dart';
import 'package:budget/widgets/navigationFramework.dart'
    show navigatorKey, snackbarKey;
import 'package:budget/widgets/util/saveFile.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _CancelFilePicker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
  }) async {
    return null;
  }

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async {
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;
  late AllWallets allWallets;
  late TransactionWallet wallet;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    defaults = await getDefaultPreferences();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = Map<String, dynamic>.from(defaults);
    appStateSettings['selectedWalletPk'] = 'wallet-try';
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'try': 1,
    };
    wallet = TransactionWallet(
      walletPk: 'wallet-try',
      name: 'Kasa',
      dateCreated: DateTime(2026, 1, 1),
      order: 0,
      currency: 'try',
      decimals: 2,
    );
    allWallets = AllWallets(
      list: [wallet],
      indexedByPk: {'wallet-try': wallet},
    );
    database = FinanceDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    await database.into(database.wallets).insert(wallet);
  });

  tearDown(() async {
    await database.close();
  });

  Widget buildLocalizedApp({
    required Widget home,
    Locale locale = const Locale('tr'),
  }) {
    return EasyLocalization(
      key: ValueKey('localized-test-${locale.languageCode}'),
      supportedLocales: const [Locale('en'), Locale('tr')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: locale,
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => Provider<AllWallets>.value(
          value: allWallets,
          child: MaterialApp(
            navigatorKey: navigatorKey,
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
            ),
            builder: (context, child) => Stack(
              children: [
                Positioned.fill(child: child!),
                Positioned.fill(child: GlobalSnackbar(key: snackbarKey)),
              ],
            ),
            home: home,
          ),
        ),
      ),
    );
  }

  Future<BuildContext> pumpContext(
    WidgetTester tester, {
    Locale locale = const Locale('tr'),
  }) async {
    late BuildContext context;
    await tester.pumpWidget(buildLocalizedApp(
      locale: locale,
      home: Scaffold(
        body: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ),
    ));
    await tester.pumpAndSettle();
    return context;
  }

  Budget budget({required bool income}) {
    return Budget(
      budgetPk: 'budget-1',
      name: 'Test',
      amount: 400,
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 2, 1),
      income: income,
      archived: false,
      addedTransactionsOnly: false,
      periodLength: 1,
      reoccurrence: BudgetReoccurence.monthly,
      dateCreated: DateTime(2026, 1, 1),
      pinned: false,
      order: 0,
      walletFk: 'wallet-try',
      isAbsoluteSpendingLimit: false,
    );
  }

  Objective objective({
    required bool income,
    required DateTime endDate,
  }) {
    return Objective(
      objectivePk: 'goal-1',
      type: ObjectiveType.goal,
      name: 'Test',
      amount: 600,
      order: 0,
      dateCreated: DateTime(2026, 1, 1),
      endDate: endDate,
      income: income,
      pinned: false,
      archived: false,
      walletFk: 'wallet-try',
    );
  }

  group('search amount parsing', () {
    void expectBounds(String input, double low, double high) {
      final bounds = parseSearchQueryForAmountText(input);
      expect(bounds, isNotNull, reason: input);
      expect(bounds!.$1, closeTo(low, 1e-9), reason: input);
      expect(bounds.$2, closeTo(high, 1e-9), reason: input);
    }

    test(
        'handles Turkish/dot decimals, grouping, custom separators and malformed input',
        () {
      appStateSettings['customNumberFormat'] = true;
      appStateSettings['numberFormatDecimal'] = ',';
      appStateSettings['numberFormatDelimiter'] = '.';

      expectBounds('12,5', 12.5, 12.6);
      expectBounds('12.5', 12.5, 12.6);
      expectBounds('1.234,56', 1234.56, 1234.57);
      expectBounds('1,234.56', 1234.56, 1234.57);
      expectBounds('1.234.567', 1234567, 1234568);
      expectBounds('1 234,5', 1234.5, 1234.6);
      expectBounds('12', 12, 13);
      for (final malformed in [
        '1.23,456',
        '12,,5',
        '12abc',
        '1e3',
        '12 34',
        '1.2.3',
        '1.234,',
      ]) {
        expect(parseSearchQueryForAmountText(malformed), isNull,
            reason: malformed);
      }

      appStateSettings['numberFormatDecimal'] = ':';
      appStateSettings['numberFormatDelimiter'] = '.';
      expectBounds('12:5', 12.5, 12.6);
      expectBounds('1.234:56', 1234.56, 1234.57);
      expectBounds('1.234', 1234, 1235);

      appStateSettings['customNumberFormat'] = false;
      expectBounds('12,5', 12.5, 12.6);
      expectBounds('12.5', 12.5, 12.6);
    });

    testWidgets(
        'amount chip is localized and current-year date chip omits the year',
        (tester) async {
      appStateSettings['customNumberFormat'] = true;
      appStateSettings['numberFormatDecimal'] = ',';
      appStateSettings['numberFormatDelimiter'] = '.';

      Widget chip(String query) => AppliedFilterChips(
            searchFilters: SearchFilters(searchQuery: query),
            openFiltersSelection: () {},
            clearSearchFilters: () {},
          );

      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('tr'),
        home: Scaffold(body: chip('12,5')),
      ));
      await tester.pumpAndSettle();
      expect(find.text('= 12,5'), findsOneWidget);

      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('tr'),
        home: Scaffold(body: chip('12.5')),
      ));
      await tester.pumpAndSettle();
      expect(find.text('= 12,5'), findsOneWidget);

      final now = DateTime.now();
      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: AppliedFilterChips(
            searchFilters: SearchFilters(
              dateTimeRange: DateTimeRange(
                start: DateTime(now.year, 3, 5),
                end: DateTime(now.year, 3, 7),
              ),
            ),
            openFiltersSelection: () {},
            clearSearchFilters: () {},
            openSelectDate: () {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('${now.year}'), findsNothing);
      expect(find.textContaining('Mar'), findsOneWidget);
    });
  });

  group('Turkish copy', () {
    test(
        'uses distinct transfer nouns, singular counts and corrected backup text',
        () {
      final en = jsonDecode(
        File('assets/translations/generated/en.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final tr = jsonDecode(
        File('assets/translations/generated/tr.json').readAsStringSync(),
      ) as Map<String, dynamic>;

      expect(tr['transfer-in'], 'Transfer Girişi');
      expect(tr['transfer-out'], 'Transfer Çıkışı');
      expect(tr['transfer-in'], isNot(tr['transfer-out']));
      expect(tr['transfer-in'], isNot('Aktarmak'));
      expect('Banka ${tr['transfer-in']}', 'Banka Transfer Girişi');
      expect('Banka ${tr['transfer-out']}', 'Banka Transfer Çıkışı');

      expect(tr['for'], 'için');
      expect(tr['more-day'], 'gün daha');
      expect(tr['more-days'], 'gün daha');
      expect(tr['overspent-amount-of'], 'bütçe aşımı');
      expect(tr['saved-amount-of'], 'biriktirildi');
      expect(tr['over-saved-amount-of'], 'hedef aşımı');
      expect(tr['budget-daily-over'],
          'Harcama: {spent} · Limit: {budget} · {days} kaldı');
      expect(tr['budget-daily-over-savings'],
          'Birikim: {spent} · Hedef: {budget} · {days} kaldı');
      expect(tr['saving-tracking'], 'Biriktirmelisin');
      expect(tr['spending-tracking'], 'Harcayabilirsin');
      expect(tr['goal-overdue'], isNot(contains('Gol')));
      expect(tr['goal-total-type'], isNot(contains('Gol')));
      expect(tr['select-backup-file-description'], isNot(contains(' or ')));
      expect(tr['import-warning-description'], isNot(contains('Kaju')));
      expect(tr['import-warning-description'], contains('Cashew'));

      for (final key in [
        'export-csv-warning-description-local',
        'budget-daily-savings',
        'budget-daily-spending',
        'budget-daily-over',
        'budget-daily-over-excess',
        'budget-daily-over-savings',
        'budget-daily-over-goal',
        'goal-daily-amount',
        'goal-daily-save',
        'goal-daily-spend',
        'goal-daily-collect',
        'goal-daily-pay',
      ]) {
        expect(en[key], isNotEmpty, reason: 'en missing $key');
        expect(tr[key], isNotEmpty, reason: 'tr missing $key');
      }
      expect(tr['export-csv-warning-description-local'],
          isNot(contains('Google Drive')));

      final csv =
          File('assets/translations/translations.csv').readAsLinesSync();
      expect(csv.where((line) => line.startsWith('"transfer-in",')).length, 1);
      expect(
          csv
              .where((line) =>
                  line.startsWith('"export-csv-warning-description-local",'))
              .length,
          1);
    });

    testWidgets(
        'daily allowance, goal and overspent phrases are natural Turkish',
        (tester) async {
      final dateNow = DateTime.now();
      final today = DateTime(dateNow.year, dateNow.month, dateNow.day);
      appStateSettings['showTotalSpentForBudget'] = false;
      appStateSettings['showTotalSpentForObjective'] = false;
      late String expenseSpending;
      late String incomeSaving;
      late String overspent;
      late String incomeOverspent;
      late String overspentTotalMode;
      late String incomeOverspentTotalMode;
      late String goalText;
      late String goalAmountOnly;
      late String overdueText;
      late String budgetOver;
      late String budgetOverIncome;
      late String budgetOverTotalMode;
      late String budgetOverIncomeTotalMode;
      late String budgetRemaining;

      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('tr'),
        home: Scaffold(
          body: Builder(builder: (context) {
            expenseSpending = getAmountPerDayString(
              context,
              totalAmount: 100,
              budgetAmount: 400,
              budget: budget(income: false),
              remainingDays: 5,
            );
            incomeSaving = getAmountPerDayString(
              context,
              totalAmount: 100,
              budgetAmount: 400,
              budget: budget(income: true),
              remainingDays: 5,
            );
            overspent = getAmountPerDayString(
              context,
              totalAmount: 500,
              budgetAmount: 400,
              budget: budget(income: false),
              remainingDays: 5,
            );
            incomeOverspent = getAmountPerDayString(
              context,
              totalAmount: 500,
              budgetAmount: 400,
              budget: budget(income: true),
              remainingDays: 5,
            );
            final goal = objective(
              income: true,
              endDate: DateTime(today.year, today.month, today.day + 4),
            );
            goalText = getObjectiveStatus(
              context,
              goal,
              100,
              0.2,
              600,
              addSpendingSavingIndication: true,
            );
            goalAmountOnly = getObjectiveStatus(
              context,
              goal,
              100,
              0.2,
              600,
            );
            final overdueGoal = objective(
              income: true,
              endDate: DateTime(today.year, today.month, today.day - 1),
            );
            overdueText =
                getObjectiveStatus(context, overdueGoal, 100, 0.2, 600);
            budgetOver = getBudgetDetailText(
              context,
              isIncome: false,
              overSpent: true,
              budgetAmountText: '₺400',
            );
            budgetOverIncome = getBudgetDetailText(
              context,
              isIncome: true,
              overSpent: true,
              budgetAmountText: '₺400',
            );
            budgetRemaining = getBudgetDetailText(
              context,
              isIncome: true,
              overSpent: false,
              budgetAmountText: '₺400',
            );

            appStateSettings['showTotalSpentForBudget'] = true;
            overspentTotalMode = getAmountPerDayString(
              context,
              totalAmount: 500,
              budgetAmount: 400,
              budget: budget(income: false),
              remainingDays: 5,
            );
            incomeOverspentTotalMode = getAmountPerDayString(
              context,
              totalAmount: 500,
              budgetAmount: 400,
              budget: budget(income: true),
              remainingDays: 5,
            );
            budgetOverTotalMode = getBudgetDetailText(
              context,
              isIncome: false,
              overSpent: true,
              budgetAmountText: '₺400',
            );
            budgetOverIncomeTotalMode = getBudgetDetailText(
              context,
              isIncome: true,
              overSpent: true,
              budgetAmountText: '₺400',
            );
            return const SizedBox();
          }),
        ),
      ));
      await tester.pumpAndSettle();

      expect(expenseSpending, contains('Günde'));
      expect(expenseSpending, contains('harcayabilirsin'));
      expect(expenseSpending, contains('5 gün daha'));
      expect(expenseSpending, isNot(contains('/gün')));
      expect(expenseSpending, isNot(contains(')')));

      expect(incomeSaving, contains('Günde'));
      expect(incomeSaving, contains('biriktirmelisin'));
      expect(incomeSaving, contains('5 gün daha'));

      expect(overspent, startsWith('Harcama: '));
      expect(overspent, contains(' · Limit: '));
      expect(overspent, endsWith(' · 5 gün kaldı'));
      expect(overspent, isNot(contains('aşıldı')));
      expect(overspent, isNot(contains('gün daha')));
      expect(overspent, isNot(contains('/')));

      expect(incomeOverspent, startsWith('Birikim: '));
      expect(incomeOverspent, contains(' · Hedef: '));
      expect(incomeOverspent, endsWith(' · 5 gün kaldı'));
      expect(incomeOverspent, isNot(contains('Harcama')));
      expect(incomeOverspent, isNot(contains('Limit')));

      expect(overspentTotalMode, startsWith('Aşım: '));
      expect(overspentTotalMode, contains(' · Limit: '));
      expect(overspentTotalMode, endsWith(' · 5 gün kaldı'));

      expect(incomeOverspentTotalMode, startsWith('Hedef aşımı: '));
      expect(incomeOverspentTotalMode, contains(' · Hedef: '));
      expect(incomeOverspentTotalMode, endsWith(' · 5 gün kaldı'));

      expect(goalText, contains('5 gün boyunca günde'));
      expect(goalText, contains('biriktir'));
      expect(goalText, isNot(contains('/gün')));
      expect(goalText, isNot(contains('için')));

      expect(goalAmountOnly, contains('5 gün boyunca günde'));
      expect(goalAmountOnly, isNot(contains('biriktir')));

      expect(overdueText, 'Hedefin süresi doldu');
      expect(budgetOver, ' bütçe aşımı');
      expect(budgetOverIncome, ' hedef aşımı');
      expect(budgetRemaining, ' / ₺400 kaldı');
      expect(budgetOverTotalMode, ' harcandı');
      expect(budgetOverIncomeTotalMode, ' biriktirildi');
    });

    testWidgets('Turkish over-budget captions wrap on narrow cards',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final budgetRange = DateTimeRange(
        start: now.subtract(const Duration(days: 1)),
        end: now.add(const Duration(days: 3)),
      );
      appStateSettings['showTotalSpentForBudget'] = false;

      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('tr'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(
                  width: 300,
                  child: DaySpending(
                    budget: budget(income: false),
                    totalAmount: 3048.59,
                    large: true,
                    budgetRange: budgetRange,
                    padding: EdgeInsetsDirectional.zero,
                  ),
                ),
                SizedBox(
                  width: 300,
                  child: DaySpending(
                    budget: budget(income: false),
                    totalAmount: 3048.59,
                    large: false,
                    budgetRange: budgetRange,
                    padding: EdgeInsetsDirectional.zero,
                  ),
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final captions = find.textContaining('Harcama:');
      expect(captions, findsNWidgets(2));
      expect(
        find.descendant(
            of: find.byType(DaySpending), matching: find.byType(FittedBox)),
        findsNothing,
      );
      for (final element in captions.evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.size.width, lessThanOrEqualTo(300));
        expect(paragraph.size.height, greaterThan(20));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('number plus noun uses singular forms in Turkish',
        (tester) async {
      final trContext = await pumpContext(tester, locale: const Locale('tr'));
      expect(recurrenceUnitLabel(trContext, 'Monthly', 3), 'ay');
      expect(
        localizedCountLabel(trContext, 3, 'transaction', 'transactions',
            lowerCase: true),
        'işlem',
      );
      expect(
        localizedCountLabel(trContext, 3, 'day', 'days', lowerCase: true),
        'gün',
      );

      final enContext = await pumpContext(tester, locale: const Locale('en'));
      expect(recurrenceUnitLabel(enContext, 'Monthly', 3), 'months');
      expect(
        localizedCountLabel(enContext, 3, 'transaction', 'transactions',
            lowerCase: true),
        'transactions',
      );
    });
  });

  group('local-only CSV and picker cancellation', () {
    test('local-only CSV copy avoids Google Drive', () {
      expect(
        exportCsvWarningDescriptionKey(localOnlyAndroidOverride: true),
        'export-csv-warning-description-local',
      );
      expect(
        exportCsvWarningDescriptionKey(localOnlyAndroidOverride: false),
        'export-csv-warning-description',
      );
    });

    testWidgets('hides Google Sheets import on local-only builds',
        (tester) async {
      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('en'),
        home: const Scaffold(
          body: SingleChildScrollView(child: ImportCSV()),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Import CSV File'), findsOneWidget);
      expect(find.text('Import Google Sheet'), findsOneWidget);

      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('en'),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: ImportCSV(localOnlyAndroidOverride: true),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Import CSV File'), findsOneWidget);
      expect(find.text('Import Google Sheet'), findsNothing);
      expect(find.textContaining('Google Drive'), findsNothing);
    });

    testWidgets('cancelling import and attachment pickers is silent',
        (tester) async {
      final originalFilePicker = FilePicker.platform;
      FilePicker.platform = _CancelFilePicker();
      addTearDown(() => FilePicker.platform = originalFilePicker);

      late BuildContext context;
      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(builder: (c) {
            context = c;
            return const SingleChildScrollView(child: ImportCSV());
          }),
        ),
      ));
      await tester.pumpAndSettle();

      expect(await importDBFileFromDevice(context), isNull);
      expect(await getFileAndUpload(), isNull);
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('error-importing'.tr()), findsNothing);
      expect(find.text('error-attaching-file'.tr()), findsNothing);
      expect(find.text('no-file-selected'.tr()), findsNothing);
    });

    testWidgets('cancelling save directory picker is silent', (tester) async {
      final originalFilePicker = FilePicker.platform;
      FilePicker.platform = _CancelFilePicker();
      addTearDown(() => FilePicker.platform = originalFilePicker);
      const pathProviderChannel =
          MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (_) async {
        throw PlatformException(code: 'unavailable');
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null));

      final context = await pumpContext(tester, locale: const Locale('en'));
      final saveResult = await saveFile(
        boxContext: context,
        dataStore: null,
        dataString: 'a,b',
        fileName: 'cancel-test.csv',
        successMessage: 'csv-saved-success'.tr(),
        errorMessage: 'error-exporting'.tr(),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(saveResult, isFalse);
      expect(find.text('no-folder-selected'.tr()), findsNothing);
    });

    testWidgets('cancelling CSV picker is silent', (tester) async {
      final originalFilePicker = FilePicker.platform;
      FilePicker.platform = _CancelFilePicker();
      addTearDown(() => FilePicker.platform = originalFilePicker);

      await tester.pumpWidget(buildLocalizedApp(
        locale: const Locale('en'),
        home: const Scaffold(
          body: SingleChildScrollView(child: ImportCSV()),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import CSV File'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('csv-error'.tr()), findsNothing);
      expect(find.text('no-file-selected'.tr()), findsNothing);
    });
  });
}
