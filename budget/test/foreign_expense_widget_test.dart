import 'dart:convert';
import 'dart:io';

import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/foreignExpense.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/foreignExpense.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

String localizedDate(String locale, DateTime date) =>
    DateFormat.yMMMd(locale).format(date);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(currenciesJSON, isNotEmpty);
  });

  setUp(() {
    appStateSettings.clear();
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 2,
      'gbp': 5,
      'try': 4,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-20';
  });

  Widget buildApp({
    required Widget home,
    Locale locale = const Locale('en'),
    ThemeMode themeMode = ThemeMode.light,
  }) {
    return EasyLocalization(
      key: ValueKey('easy-${locale.toLanguageTag()}-${themeMode.name}'),
      supportedLocales: const [Locale('en'), Locale('tr')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: locale,
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => MaterialApp(
          locale: locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.dark,
            ),
          ),
          themeMode: themeMode,
          home: home,
        ),
      ),
    );
  }

  Future<void> pumpSection(
    WidgetTester tester, {
    required ValueChanged<ForeignExpense?> onChanged,
    ForeignExpense? expense,
    String walletCurrency = 'try',
    int decimals = 2,
    double? initialAmount,
    Locale locale = const Locale('en'),
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(420, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      buildApp(
        locale: locale,
        themeMode: themeMode,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ForeignExpenseSection(
              walletCurrency: walletCurrency,
              decimals: decimals,
              initialAmount: initialAmount,
              expense: expense,
              onChanged: onChanged,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseCurrency(
    WidgetTester tester,
    String search,
    String expectedOptionKey,
  ) async {
    await tester.tap(find.byKey(const Key('fx-currency-selector')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-currency-picker')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('fx-currency-search')),
      search,
    );
    await tester.pump();
    final option = find.byKey(Key('fx-currency-option-$expectedOptionKey'));
    expect(option, findsOneWidget);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-currency-picker')), findsNothing);
  }

  testWidgets(
      'subtle action renders localized label and cancellation is silent',
      (tester) async {
    final changes = <ForeignExpense?>[];
    await pumpSection(
      tester,
      locale: const Locale('tr'),
      onChanged: changes.add,
    );

    expect(find.text('Farklı para birimi'), findsOneWidget);
    expect(find.byKey(const Key('fx-add-action')), findsOneWidget);

    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-editor')), findsOneWidget);
    expect(find.text('Döviz harcaması'), findsOneWidget);
    expect(find.text('Döviz birimi'), findsOneWidget);
    expect(find.text('Para birimi seç'), findsOneWidget);

    await tester.tap(find.byKey(const Key('fx-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-editor')), findsNothing);
    expect(changes, isEmpty);
  });

  testWidgets('searchable picker excludes same currency and trl',
      (tester) async {
    final changes = <ForeignExpense?>[];
    await pumpSection(tester, onChanged: changes.add);

    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fx-currency-selector')));
    await tester.pumpAndSettle();

    final search = find.byKey(const Key('fx-currency-search'));
    await tester.enterText(search, 'TRY');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-try')), findsNothing);

    await tester.enterText(search, 'trl');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-trl')), findsNothing);
    expect(find.text('No currencies found.'), findsOneWidget);

    await tester.enterText(search, 'Turkish Lira');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-try')), findsNothing);
    expect(find.text('No currencies found.'), findsOneWidget);

    await tester.enterText(search, 'usd');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-usd')), findsOneWidget);
    expect(
      tester.widget<ListTile>(find.byType(ListTile).first).key,
      const Key('fx-currency-option-usd'),
    );

    await tester.enterText(search, 'Euro');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-eur')), findsOneWidget);
    expect(find.byKey(const Key('fx-currency-option-euroc')), findsOneWidget);
    expect(
      tester.widget<ListTile>(find.byType(ListTile).first).key,
      const Key('fx-currency-option-eur'),
    );
    await tester.tap(find.byKey(const Key('fx-currency-option-eur')));
    await tester.pumpAndSettle();
    expect(find.textContaining('EUR'), findsWidgets);
  });

  testWidgets(
      'creating an expense accepts Turkish decimal comma and dot, auto-estimates and reports after close',
      (tester) async {
    final changes = <ForeignExpense?>[];
    var editorPresentAtCallback = true;
    await pumpSection(
      tester,
      locale: const Locale('tr'),
      initialAmount: 250,
      onChanged: (value) {
        editorPresentAtCallback =
            find.byKey(const Key('fx-editor')).evaluate().isNotEmpty;
        changes.add(value);
      },
    );

    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-use-initial-amount')), findsOneWidget);
    await chooseCurrency(tester, 'Euro', 'eur');

    await tester.enterText(
      find.byKey(const Key('fx-original-field')),
      '12,5',
    );
    await tester.pump();

    expect(find.byKey(const Key('fx-preview')), findsOneWidget);
    expect(find.textContaining('25,00'), findsWidgets);
    expect(find.text('Tahmin'), findsOneWidget);
    expect(find.textContaining('1 EUR = 2,00 TRY'), findsOneWidget);
    expect(
      find.textContaining(localizedDate('tr', DateTime(2026, 12, 20))),
      findsWidgets,
    );
    expect(find.text('Banka tutarı (isteğe bağlı)'), findsOneWidget);
    expect(
      find.text('Piyasa tahminini kullanmak için boş bırakın.'),
      findsOneWidget,
    );

    final apply = find.byKey(const Key('fx-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
    await tester.tap(apply);
    await tester.pumpAndSettle();

    expect(changes, hasLength(1));
    expect(editorPresentAtCallback, isFalse);
    final created = changes.single!;
    expect(created.foreignCurrency, 'eur');
    expect(created.walletCurrency, 'try');
    expect(created.foreignAmount, 12.5);
    expect(created.rate, 2);
    expect(created.quoteAmount, 25);
    expect(created.walletAmount, 25);
    expect(created.confirmed, isFalse);
    expect(created.confirmedAt, isNull);
    expect(created.rateDate, '2026-12-20');
  });

  testWidgets(
      'dot decimal and grouped input also parse and confirm equal estimate',
      (tester) async {
    final changes = <ForeignExpense?>[];
    await pumpSection(tester, onChanged: changes.add);

    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    await chooseCurrency(tester, 'Euro', 'eur');

    await tester.enterText(
      find.byKey(const Key('fx-original-field')),
      '1,234.56',
    );
    await tester.pump();
    // rate 2 -> 2469.12 TRY
    expect(find.textContaining('2,469.12'), findsWidgets);

    expect(
      find.textContaining('Confirm estimate as bank amount'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('fx-use-estimate')));
    await tester.pump();
    final bankField = tester.widget<TextField>(
      find.byKey(const Key('fx-bank-field')),
    );
    expect(bankField.controller!.text, '2469.12');
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Same as estimate'), findsOneWidget);

    await tester.tap(find.byKey(const Key('fx-apply')));
    await tester.pumpAndSettle();
    expect(changes, hasLength(1));
    final created = changes.single!;
    expect(created.foreignAmount, 1234.56);
    expect(created.walletAmount, 2469.12);
    expect(created.quoteAmount, 2469.12);
    expect(created.confirmed, isTrue);
    expect(created.confirmedAt, isNotNull);
    expect(created.difference, 0);
    expect(created.bankRate, closeTo(2.0, 1e-9));
  });

  testWidgets('saved quote is preserved on reopen when market rates changed',
      (tester) async {
    final saved = ForeignExpense.calculate(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 100,
      decimals: 2,
      settings: appStateSettings,
      now: DateTime(2026, 12, 19, 10),
    )!;
    expect(saved.quoteAmount, 200);
    expect(saved.rate, 2);
    expect(saved.rateDate, '2026-12-20');

    // Market moved drastically and has a newer date.
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 1,
      'try': 100,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-28';

    final changes = <ForeignExpense?>[];
    await pumpSection(
      tester,
      expense: saved,
      onChanged: changes.add,
    );

    await tester.tap(find.byKey(const Key('fx-section-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-preview')), findsOneWidget);
    expect(find.textContaining('200.00'), findsWidgets);
    expect(find.textContaining('1 EUR = 2.00 TRY'), findsWidgets);
    expect(
      find.textContaining(localizedDate('en', DateTime(2026, 12, 20))),
      findsWidgets,
    );
    expect(
      find.textContaining(localizedDate('en', DateTime(2026, 12, 28))),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('fx-apply')));
    await tester.pumpAndSettle();
    final result = changes.single!;
    expect(result.rate, 2);
    expect(result.quoteAmount, 200);
    expect(result.walletAmount, 200);
    expect(result.rateDate, saved.rateDate);
    expect(result.capturedAt, saved.capturedAt);
    expect(result.confirmed, isFalse);
  });

  testWidgets(
      'changing original on saved confirmed entry requires check, keeps old rate and never overwrites bank amount',
      (tester) async {
    final saved = ForeignExpense(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 100,
      walletAmount: 205,
      quoteAmount: 200,
      rate: 2,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 1,
      'try': 100,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-28';

    final changes = <ForeignExpense?>[];
    await pumpSection(tester, expense: saved, onChanged: changes.add);

    await tester.tap(find.byKey(const Key('fx-section-card')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('fx-bank-field')))
          .controller!
          .text,
      '205',
    );

    await tester.enterText(
      find.byKey(const Key('fx-original-field')),
      '150',
    );
    await tester.pump();

    expect(find.byKey(const Key('fx-change-original-check')), findsOneWidget);
    expect(find.text('Original amount changed'), findsOneWidget);
    final apply = find.byKey(const Key('fx-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);
    // Bank amount is untouched, quote uses the saved rate (150 * 2 = 300),
    // not the new market rate (150 * 100 = 15000).
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('fx-bank-field')))
          .controller!
          .text,
      '205',
    );
    expect(find.textContaining('205.00'), findsWidgets);
    expect(find.textContaining('300.00'), findsWidgets);
    expect(find.textContaining('15000'), findsNothing);

    await tester.tap(find.byKey(const Key('fx-change-original-checkbox')));
    await tester.pump();
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);

    await tester.tap(apply);
    await tester.pumpAndSettle();
    final result = changes.single!;
    expect(result.foreignAmount, 150);
    expect(result.walletAmount, 205);
    expect(result.quoteAmount, 300);
    expect(result.rate, 2);
    expect(result.rateDate, '2026-12-19');
    expect(result.capturedAt, saved.capturedAt);
    expect(result.confirmedAt, saved.confirmedAt);
    expect(result.confirmed, isTrue);
  });

  testWidgets('changing currency refreshes market rate but keeps bank amount',
      (tester) async {
    final saved = ForeignExpense(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 100,
      walletAmount: 205,
      quoteAmount: 200,
      rate: 2,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 1,
      'gbp': 5,
      'try': 100,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-28';

    final changes = <ForeignExpense?>[];
    await pumpSection(tester, expense: saved, onChanged: changes.add);

    await tester.tap(find.byKey(const Key('fx-section-card')));
    await tester.pumpAndSettle();
    await chooseCurrency(tester, 'Pound', 'gbp');
    await tester.pump();

    expect(
      find.text('Market rate will be refreshed for the new currency.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('fx-bank-field')))
          .controller!
          .text,
      '205',
    );
    // gbp -> try = 100 / 5 = 20, quote = 2000; wallet remains confirmed 205.
    expect(find.textContaining('20.00 TRY'), findsWidgets);
    expect(find.textContaining('2,000.00'), findsWidgets);
    expect(find.textContaining('205.00'), findsWidgets);

    await tester.tap(find.byKey(const Key('fx-apply')));
    await tester.pumpAndSettle();
    final result = changes.single!;
    expect(result.foreignCurrency, 'gbp');
    expect(result.walletAmount, 205);
    expect(result.rate, 20);
    expect(result.quoteAmount, 2000);
    expect(result.rateDate, '2026-12-28');
    expect(result.confirmed, isTrue);
  });

  testWidgets('no market rate requires bank amount and validates inline',
      (tester) async {
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'try': 4};
    final changes = <ForeignExpense?>[];
    await pumpSection(tester, onChanged: changes.add);

    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    await chooseCurrency(tester, 'Euro', 'eur');

    await tester.enterText(find.byKey(const Key('fx-original-field')), '0');
    await tester.pump();
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
    expect(find.byKey(const Key('fx-preview')), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);

    await tester.enterText(find.byKey(const Key('fx-original-field')), '100');
    await tester.pump();
    expect(
      find.textContaining('No market rate available for this currency pair.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Enter the bank amount to continue.'),
      findsOneWidget,
    );
    expect(find.text('Bank amount (required)'), findsOneWidget);
    expect(find.text('Bank amount (optional)'), findsNothing);
    expect(
      find.text('Leave empty to use the market estimate.'),
      findsNothing,
    );
    final apply = find.byKey(const Key('fx-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('fx-bank-field')), '0');
    await tester.pump();
    expect(
      find.text('Enter a valid amount greater than zero.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('fx-bank-field')), '450');
    await tester.pump();
    expect(find.byKey(const Key('fx-preview')), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.textContaining('No market estimate available'), findsWidgets);
    expect(find.textContaining('Reference date'), findsNothing);
    expect(find.textContaining('Recorded'), findsWidgets);
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);

    await tester.tap(apply);
    await tester.pumpAndSettle();
    final result = changes.single!;
    expect(result.foreignAmount, 100);
    expect(result.walletAmount, 450);
    expect(result.rate, isNull);
    expect(result.quoteAmount, isNull);
    expect(result.rateDate, isNull);
    expect(result.confirmed, isTrue);
    expect(result.bankRate, closeTo(4.5, 1e-9));
  });

  testWidgets('detail shows signed market difference with text and colors',
      (tester) async {
    final extra = ForeignExpense(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 100,
      walletAmount: 205,
      quoteAmount: 200,
      rate: 2,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    final changes = <ForeignExpense?>[];
    await pumpSection(tester, expense: extra, onChanged: changes.add);

    // Compact detail contains all required summary values.
    expect(find.textContaining('100.00'), findsWidgets);
    expect(find.textContaining('205.00'), findsWidgets);
    expect(
      find.textContaining(localizedDate('en', DateTime(2026, 12, 19))),
      findsWidgets,
    );
    expect(find.textContaining('1 EUR = 2.05 TRY'), findsWidgets);
    expect(find.text('+₺5.00'), findsOneWidget);
    expect(find.text('(+2.50%)'), findsOneWidget);
    expect(find.text('Extra paid'), findsOneWidget);
    expect(find.textContaining('commission'), findsNothing);

    final extraText = tester.widget<Text>(find.text('Extra paid'));
    expect(extraText.style?.color, const Color(0xFFC62828));

    await tester.tap(find.byKey(const Key('fx-expand-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-detail-expanded')), findsOneWidget);
    expect(find.byKey(const Key('fx-editor')), findsNothing);
    expect(find.text('Original'), findsOneWidget);
    expect(find.text('Estimated wallet amount'), findsOneWidget);
    expect(find.text('Confirmed wallet amount'), findsOneWidget);
    expect(find.text('Market rate'), findsOneWidget);
    expect(find.text('Bank rate'), findsOneWidget);
    expect(find.text('Market difference'), findsOneWidget);
    expect(find.text('Reference date'), findsOneWidget);
    expect(find.text('Recorded'), findsOneWidget);
    expect(find.text('Confirmed on'), findsOneWidget);
    // The market difference is shown once even when details are expanded.
    expect(find.text('Extra paid'), findsOneWidget);
    expect(find.text('+₺5.00'), findsOneWidget);

    // Savings use green and explicit text, not color alone; dark theme works.
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 2, 'try': 4};
    final savings = ForeignExpense(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 100,
      walletAmount: 195,
      quoteAmount: 200,
      rate: 2,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    await pumpSection(
      tester,
      expense: savings,
      themeMode: ThemeMode.dark,
      size: const Size(320, 640),
      onChanged: changes.add,
    );
    expect(find.text('-₺5.00'), findsOneWidget);
    expect(find.text('(-2.50%)'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    final savingsText = tester.widget<Text>(find.text('Savings'));
    expect(savingsText.style?.color, const Color(0xFF81C784));
  });

  testWidgets('remove reports null and cancel keeps existing entry',
      (tester) async {
    final saved = ForeignExpense(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 100,
      walletAmount: 200,
      quoteAmount: 200,
      rate: 2,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: null,
    );
    final changes = <ForeignExpense?>[];
    await pumpSection(tester, expense: saved, onChanged: changes.add);

    expect(find.byKey(const Key('fx-card-enter-bank')), findsOneWidget);
    expect(find.byTooltip('Enter bank amount'), findsOneWidget);
    expect(find.bySemanticsLabel('Enter bank amount'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fx-card-enter-bank')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-editor')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);

    await tester.tap(find.byKey(const Key('fx-section-card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fx-remove')));
    await tester.pumpAndSettle();
    expect(changes, [null]);
  });

  testWidgets(
      'showForeignExpenseEditor reports accepted result only after close',
      (tester) async {
    final changes = <ForeignExpense?>[];
    var editorPresentAtCallback = true;
    await tester.pumpWidget(
      buildApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open-fx'),
                onPressed: () {
                  showForeignExpenseEditor(
                    context,
                    walletCurrency: 'try',
                    decimals: 2,
                    initialAmount: 100,
                    expense: null,
                    onChanged: (value) {
                      editorPresentAtCallback = find
                          .byKey(const Key('fx-editor'))
                          .evaluate()
                          .isNotEmpty;
                      changes.add(value);
                    },
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-fx')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fx-close')));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);

    await tester.tap(find.byKey(const Key('open-fx')));
    await tester.pumpAndSettle();
    await chooseCurrency(tester, 'Euro', 'eur');
    await tester.enterText(find.byKey(const Key('fx-original-field')), '50');
    await tester.pump();
    await tester.tap(find.byKey(const Key('fx-apply')));
    await tester.pumpAndSettle();
    expect(changes, hasLength(1));
    expect(editorPresentAtCallback, isFalse);
    expect(changes.single!.foreignAmount, 50);
    expect(changes.single!.walletAmount, 100);
  });

  testWidgets(
      'rejects malformed grouping and excessive bank precision but keeps grouped formats',
      (tester) async {
    final changes = <ForeignExpense?>[];
    await pumpSection(tester, onChanged: changes.add);
    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    await chooseCurrency(tester, 'Euro', 'eur');

    final originalField = find.byKey(const Key('fx-original-field'));
    final apply = find.byKey(const Key('fx-apply'));
    for (final malformed in ['2..14', '1,2,3', '1,2.34']) {
      await tester.enterText(originalField, malformed);
      await tester.pump();
      expect(
        find.text('Enter an amount greater than zero.'),
        findsOneWidget,
        reason: 'malformed input $malformed must be rejected',
      );
      expect(find.byKey(const Key('fx-preview')), findsNothing);
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
    }

    await tester.enterText(originalField, '1.234,56');
    await tester.pump();
    expect(find.byKey(const Key('fx-preview')), findsOneWidget);
    expect(find.textContaining('2,469.12'), findsWidgets);
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);

    await tester.enterText(originalField, '1,234.56');
    await tester.pump();
    expect(find.textContaining('2,469.12'), findsWidgets);

    final bankField = find.byKey(const Key('fx-bank-field'));
    await tester.enterText(bankField, '2,469.123');
    await tester.pump();
    expect(
      find.text('Too many decimal places for the wallet currency.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);

    await tester.enterText(bankField, '2,469.12');
    await tester.pump();
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final created = changes.single!;
    expect(created.foreignAmount, 1234.56);
    expect(created.walletAmount, 2469.12);
    expect(created.confirmed, isTrue);
  });

  testWidgets('details include currency codes for ambiguous symbols',
      (tester) async {
    final saved = ForeignExpense(
      foreignCurrency: 'cad',
      walletCurrency: 'usd',
      foreignAmount: 100,
      walletAmount: 105,
      quoteAmount: 100,
      rate: 1,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    await pumpSection(
      tester,
      walletCurrency: 'usd',
      expense: saved,
      onChanged: (_) {},
    );
    expect(find.textContaining(r'$100.00 CAD'), findsWidgets);
    expect(find.textContaining(r'$105.00 USD'), findsWidgets);
    expect(find.textContaining(r'+$5.00 USD'), findsWidgets);
    await tester.tap(find.byKey(const Key('fx-expand-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('CAD'), findsWidgets);
    expect(find.textContaining('USD'), findsWidgets);
  });

  testWidgets('foreign amounts preserve 3 decimals and custom formatting',
      (tester) async {
    appStateSettings.addAll({
      'customNumberFormat': true,
      'numberFormatDelimiter': '.',
      'numberFormatDecimal': ',',
      'numberFormatCurrencyFirst': true,
    });
    final saved = ForeignExpense(
      foreignCurrency: 'kwd',
      walletCurrency: 'try',
      foreignAmount: 1234.567,
      walletAmount: 50000,
      quoteAmount: 50000,
      rate: 40.5,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    await pumpSection(tester, expense: saved, onChanged: (_) {});

    expect(find.textContaining('1.234,567'), findsWidgets);
    expect(find.textContaining('50.000,00'), findsWidgets);
    expect(
      find.textContaining(localizedDate('en', DateTime(2026, 12, 19))),
      findsWidgets,
    );
    expect(find.textContaining('2026-12-19'), findsNothing);

    await tester.tap(find.byKey(const Key('fx-section-card')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1.234,567'), findsWidgets);
  });

  testWidgets('foreign amounts follow compact number setting', (tester) async {
    appStateSettings['shortNumberFormat'] = 'compact';
    final saved = ForeignExpense(
      foreignCurrency: 'kwd',
      walletCurrency: 'try',
      foreignAmount: 1234567.89,
      walletAmount: 50000000,
      quoteAmount: 50000000,
      rate: 40.5,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    await pumpSection(tester, expense: saved, onChanged: (_) {});

    expect(find.textContaining('1.23M'), findsWidgets);
    expect(find.textContaining('50M'), findsWidgets);
  });

  testWidgets('small width layout scrolls without overflow', (tester) async {
    final saved = ForeignExpense(
      foreignCurrency: 'eur',
      walletCurrency: 'try',
      foreignAmount: 1234.56,
      walletAmount: 2469.12,
      quoteAmount: 2400,
      rate: 2,
      capturedAt: DateTime(2026, 12, 19, 10),
      rateDate: '2026-12-19',
      confirmedAt: DateTime(2026, 12, 20, 9),
    );
    final changes = <ForeignExpense?>[];
    await pumpSection(
      tester,
      locale: const Locale('tr'),
      themeMode: ThemeMode.dark,
      expense: saved,
      size: const Size(280, 520),
      onChanged: changes.add,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('fx-expand-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-detail-expanded')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('fx-section-card')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('fx-editor')), findsOneWidget);
    await tester.drag(
        find.byKey(const Key('fx-editor')), const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('translation sources contain required TR and EN keys', () {
    final en = jsonDecode(
      File('assets/translations/generated/en.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final tr = jsonDecode(
      File('assets/translations/generated/tr.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(en['fx-action'], 'Foreign currency');
    expect(tr['fx-action'], 'Farklı para birimi');
    expect(en['fx-incompatible'], isNotEmpty);
    expect(
      tr['fx-incompatible'],
      'Önce döviz bilgilerini kaldır veya önceki hesaba ve normal harcamaya dön.',
    );
    expect(en['fx-use-estimate'], 'Confirm estimate as bank amount');
    expect(tr['fx-use-estimate'], 'Tahmini banka tutarı olarak onayla');
    expect(tr['fx-currency-label'], 'Döviz birimi');
    expect(en['fx-bank-amount-required'], 'Bank amount (required)');
    expect(tr['fx-bank-amount-required'], 'Banka tutarı (zorunlu)');
    for (final key in [
      'fx-title',
      'fx-original-amount',
      'fx-bank-amount',
      'fx-bank-amount-required',
      'fx-enter-bank',
      'fx-currency-label',
      'fx-wallet-currency-incompatible',
      'fx-wallet-merge-incompatible',
      'fx-bulk-move-incompatible',
      'fx-estimated-wallet',
      'fx-confirmed-wallet',
      'fx-market-rate',
      'fx-bank-rate',
      'fx-market-difference',
      'fx-extra',
      'fx-savings',
      'fx-remove',
      'fx-clear',
      'fx-bank-precision',
      'fx-expand',
      'fx-collapse',
      'erase-everything-local-description',
      'transfer-currency-hint',
      'transfer-title-placeholder',
      'fx-no-rate-pair',
      'fx-open-exchange-rates',
    ]) {
      expect(en[key], isNotEmpty, reason: 'en missing $key');
      expect(tr[key], isNotEmpty, reason: 'tr missing $key');
    }
    final csv = File('assets/translations/translations.csv').readAsLinesSync();
    final header = csv.first;
    expect(header, contains('"en"'));
    expect(header, contains('"tr"'));
    for (final key in ['"fx-action"', '"fx-incompatible"']) {
      expect(
        csv.where((line) => line.startsWith('$key,')).length,
        1,
        reason: 'csv should contain one $key row',
      );
    }
  });
}
