import 'dart:convert';
import 'dart:io';

import 'package:budget/pages/exchangeRatesPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/currencyLocalization.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/exchangeRate.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/currencyPicker.dart';
import 'package:budget/widgets/foreignExpense.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    currenciesJSON = jsonDecode(
      File('assets/static/generated/currencies.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    defaults = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = Map<String, dynamic>.from(defaults);
    appStateSettings['customCurrencies'] = <dynamic>[];
    appStateSettings['customCurrencyAmounts'] = <dynamic, dynamic>{};
    appStateSettings['cachedCurrencyExchange'] = <dynamic, dynamic>{};
    appStateSettings['selectedWalletPk'] = 'wallet-usd';
  });

  Widget buildApp(Widget home, {Locale locale = const Locale('tr')}) {
    return EasyLocalization(
      key: ValueKey('easy-currency-${locale.toLanguageTag()}'),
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
          home: home,
        ),
      ),
    );
  }

  String renderedText(WidgetTester tester) {
    final buffer = StringBuffer();
    for (final widget in tester.widgetList<Text>(find.byType(Text))) {
      buffer.writeln(widget.data ?? widget.textSpan?.toPlainText() ?? '');
    }
    for (final widget in tester.widgetList<RichText>(find.byType(RichText))) {
      buffer.writeln(widget.text.toPlainText());
    }
    return buffer.toString();
  }

  test('Turkish currency aliases match dolar, avro, sterlin and Türk lirası',
      () {
    expect(currencyMatchesSearch('usd', 'dolar'), isTrue);
    expect(currencyMatchesSearch('usd', 'ABD Doları'), isTrue);
    expect(currencyMatchesSearch('eur', 'avro'), isTrue);
    expect(currencyMatchesSearch('gbp', 'sterlin'), isTrue);
    expect(currencyMatchesSearch('try', 'Türk lirası'), isTrue);
    expect(currencyMatchesSearch('try', 'turk lirasi'), isTrue);
    expect(currencyMatchesSearch('trl', 'Türk lirası'), isTrue);
    expect(currencyMatchesSearch('try', 'dolar'), isFalse);
    expect(currencyMatchesSearch('eur', 'sterlin'), isFalse);
  });

  test('localized currency names render Turkish labels in Turkish locale', () {
    expect(localizedCurrencyName('usd', localeCode: 'tr'), 'ABD Doları');
    expect(
        localizedCurrencyName('gbp', localeCode: 'tr-TR'), 'İngiliz Sterlini');
    expect(localizedCurrencyName('try', localeCode: 'tr'), 'Türk Lirası');
    expect(localizedCurrencyName('usd', localeCode: 'en'), 'Dollar');
    expect(currencyListSubtitle('usd', localeCode: 'tr'), 'ABD Doları');
    expect(currencyListSubtitle('usd', localeCode: 'en'), 'United States');
  });

  test('displayed rates use genuine cached values and never invent 1:1', () {
    final settings = <String, dynamic>{
      'customCurrencyAmounts': <String, dynamic>{},
      'cachedCurrencyExchange': <String, dynamic>{
        'eur': 0.5,
        'btc': 0.00000032,
        'try': 51.62679449,
      },
    };
    expect(displayedExchangeRateFor('eur', settings), 0.5);
    expect(displayedExchangeRateFor('btc', settings), 0.00000032);
    expect(displayedExchangeRateFor('trl', settings), 51.62679449);
    expect(displayedExchangeRateFor('zzz', settings), isNull);
    expect(displayedExchangeRateFor('usd', settings), 1);
    settings['customCurrencyAmounts'] = <String, dynamic>{'eur': 1.25};
    expect(displayedExchangeRateFor('eur', settings), 1.25);
    settings['cachedCurrencyExchange'] = <String, dynamic>{'eur': 0};
    settings['customCurrencyAmounts'] = <String, dynamic>{};
    expect(displayedExchangeRateFor('eur', settings), isNull);
    // A custom USD override is real stored state and must render consistently
    // with exchangeRateFor rather than being hidden behind the USD=1 fallback.
    final usdOverride = <String, dynamic>{
      'customCurrencyAmounts': <String, dynamic>{'usd': 1.5},
      'cachedCurrencyExchange': <String, dynamic>{'usd': 1},
    };
    expect(displayedExchangeRateFor('usd', usdOverride), 1.5);
    expect(exchangeRateFor('usd', usdOverride), 1.5);
  });

  test('rate formatting is localized, readable and preserves tiny values', () {
    expect(formatExchangeRateValue(51.62679449, localeCode: 'tr'), '51,6268');
    expect(formatExchangeRateValue(40, localeCode: 'tr'), '40');
    expect(formatExchangeRateValue(1234.5678, localeCode: 'en'), '1,234.57');
    expect(formatExchangeRateValue(0.00000032, localeCode: 'tr'), '0,00000032');
    expect(formatExchangeRateValue(0.00000032, localeCode: 'en'), '0.00000032');
    expect(
        formatExchangeRateValue(2, localeCode: 'tr', minimumFractionDigits: 2),
        '2,00');
    final tiny = formatExchangeRateValue(0.00000000000000012, localeCode: 'tr');
    expect(tiny, isNot('0'));
    expect(tiny, isNot('0,00'));
    final parsed = double.parse(tiny.replaceAll('.', '').replaceAll(',', '.'));
    expect(parsed, greaterThan(0));
  });

  testWidgets(
      'exchange rates page shows cached custom rate or explicit unavailable',
      (tester) async {
    appStateSettings['customCurrencies'] = <dynamic>['btc', 'zzz'];
    appStateSettings['customCurrencyAmounts'] = <dynamic, dynamic>{};
    appStateSettings['cachedCurrencyExchange'] = <dynamic, dynamic>{
      'usd': 1,
      'try': 51.62679449,
      'btc': 0.00000032,
    };
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(buildApp(const Scaffold(body: ExchangeRates())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final en = jsonDecode(
      File('assets/translations/generated/tr.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    var text = renderedText(tester);
    expect(text, contains('1 USD'));
    expect(text, contains('1 USD = 0,00000032 BTC · Bitcoin'));
    expect(text, contains('ZZZ\n' + (en['fx-no-rate'] as String)));
    expect(text, isNot(contains('1 USD = ' + (en['fx-no-rate'] as String))));
    expect(text, isNot(contains('1 USD = 1 BTC')));
    expect(text, isNot(contains('1 USD = 1 ZZZ')));
    expect(text, isNot(contains('00000000000000')));
    expect(text, contains('1 USD = 51,6268 TRY · Türk Lirası'));

    await tester.enterText(find.byType(TextField).first, 'dolar');
    await tester.pump();
    text = renderedText(tester);
    expect(text, contains('USD'));
    expect(text, isNot(contains('BTC')));
  });

  testWidgets('wallet currency picker searches Turkish aliases and localizes',
      (tester) async {
    appStateSettings['customCurrencies'] = <dynamic>[];
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(buildApp(
      Scaffold(
        body: CustomScrollView(
          slivers: [
            CurrencyPicker(
              showExchangeRateInfoNotice: false,
              initialCurrency: 'usd',
              onSelected: (_) {},
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'sterlin');
    await tester.pump();
    expect(find.text('GBP'), findsWidgets);
    expect(find.text('İngiliz Sterlini'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'avro');
    await tester.pump();
    expect(find.text('EUR'), findsWidgets);
    expect(find.text('Euro'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'Türk lirası');
    await tester.pump();
    expect(find.text('TRY'), findsWidgets);
    expect(find.text('Türk Lirası'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'dolar');
    await tester.pump();
    expect(find.text('USD'), findsWidgets);
    expect(find.text('ABD Doları'), findsWidgets);
  });

  testWidgets('FX picker searches Turkish aliases and localizes selection',
      (tester) async {
    appStateSettings['cachedCurrencyExchange'] = <dynamic, dynamic>{
      'usd': 1,
      'eur': 2,
      'gbp': 4,
      'try': 40,
    };
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(buildApp(
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ForeignExpenseSection(
            walletCurrency: 'usd',
            decimals: 2,
            initialAmount: 100,
            expense: null,
            onChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fx-currency-selector')));
    await tester.pumpAndSettle();

    final search = find.byKey(const Key('fx-currency-search'));
    await tester.enterText(search, 'sterlin');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-gbp')), findsOneWidget);
    expect(find.textContaining('GBP · İngiliz Sterlini'), findsOneWidget);

    await tester.enterText(search, 'avro');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-eur')), findsOneWidget);
    expect(find.textContaining('EUR · Euro'), findsOneWidget);

    await tester.enterText(search, 'türk lirası');
    await tester.pump();
    expect(find.byKey(const Key('fx-currency-option-try')), findsOneWidget);
    expect(find.textContaining('TRY · Türk Lirası'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fx-currency-option-try')));
    await tester.pumpAndSettle();
    expect(find.textContaining('TRY · Türk Lirası'), findsOneWidget);
  });

  testWidgets('FX rate line keeps tiny rates nonzero and localized',
      (tester) async {
    appStateSettings['cachedCurrencyExchange'] = <dynamic, dynamic>{
      'usd': 1,
      'btc': 0.00000032,
    };
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(buildApp(
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ForeignExpenseSection(
            walletCurrency: 'btc',
            decimals: 8,
            initialAmount: 1,
            expense: null,
            onChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fx-add-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fx-currency-selector')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('fx-currency-search')),
      'dolar',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('fx-currency-option-usd')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fx-original-field')), '1');
    await tester.pump();
    expect(renderedText(tester), contains('1 USD = 0,00000032 BTC'));
  });
}
