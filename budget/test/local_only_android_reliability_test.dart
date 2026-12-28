import 'package:budget/pages/transactionsSearchPage.dart';
import 'dart:async';
import 'dart:convert';

import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/initializeNotifications.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings.clear();
    appStateSettings['cachedCurrencyExchange'] = {
      'usd': 1,
      'eur': 2,
    };
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-20';
  });

  test('cloud preferences cannot activate shared edits on a local restore', () {
    final settings = <String, dynamic>{
      'sharedBudgets': true,
      'backupSync': true,
      'forceAutoLogin': true,
      'selectedWalletPk': 'account',
    };
    applyLocalOnlySettings(settings);
    expect(settings['sharedBudgets'], isFalse);
    expect(settings['backupSync'], isFalse);
    expect(settings['forceAutoLogin'], isFalse);
    expect(settings['selectedWalletPk'], 'account');
  });

  test('startup errors can be localized before settings are loaded', () {
    expect(
        const RootBundleAssetLoaderCustomLocaleLoader()
            .getLocalePath('translations', const Locale('tr')),
        'translations/tr.json');
  });

  Future<BuildContext> pumpContext(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));
    return context;
  }

  Widget buildLocalizedApp(Widget home) {
    return EasyLocalization(
      key: const ValueKey('easy-en'),
      supportedLocales: const [Locale('en'), Locale('tr')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => MaterialApp(
          locale: context.locale,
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

  testWidgets('clearing a search cancels pending text even on a narrow screen',
      (tester) async {
    appStateSettings.addAll({'materialYou': true, 'incognitoKeyboard': true});
    final queries = <String?>[];
    final controller = TextEditingController(text: 'initial');
    addTearDown(controller.dispose);
    await tester.pumpWidget(buildLocalizedApp(Scaffold(
        body: SizedBox(
      width: 170,
      child:
          TransactionSearchInput(controller: controller, onQuery: queries.add),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('initial'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.text, isEmpty);
    expect(queries, [null]);
    await tester.enterText(find.byType(TextField), 'train');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 600));
    expect(queries, [null, 'train']);
    await tester.enterText(find.byType(TextField), 'late');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 600));
    expect(queries, [null, 'train']);
  });

  group('exchange rates', () {
    test('valid response replaces cached rates and provider date', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'date': '2026-12-28',
            'usd': {'eur': 1.1, 'try': 42.0},
          }),
          200,
        );
      });

      final updated = await getExchangeRates(
        client: client,
        timeout: const Duration(seconds: 1),
      );

      expect(updated, isTrue);
      expect(appStateSettings['cachedCurrencyExchange'], {
        'eur': 1.1,
        'try': 42.0,
      });
      expect(appStateSettings['cachedCurrencyExchangeDate'], '2026-12-28');
      final stored = jsonDecode(sharedPreferences.getString('userSettings')!);
      expect(stored['cachedCurrencyExchange'], {'eur': 1.1, 'try': 42.0});
      expect(stored['cachedCurrencyExchangeDate'], '2026-12-28');
    });

    test('failed or malformed responses preserve the existing cache', () async {
      final failures = <Future<http.Response> Function()>[
        () async => http.Response('server error', 503),
        () async => http.Response('not json', 200),
        () async => http.Response('{"usd":{"eur":-1}}', 200),
        () async => http.Response(jsonEncode({'usd': {}}), 200),
        () async => http.Response(jsonEncode({'usd': []}), 200),
        () async => throw http.ClientException('offline'),
      ];

      for (final failure in failures) {
        appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 2};
        appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-20';
        final client = MockClient((request) => failure());

        expect(
          await getExchangeRates(
            client: client,
            timeout: const Duration(seconds: 1),
          ),
          isFalse,
        );
        expect(
            appStateSettings['cachedCurrencyExchange'], {'usd': 1, 'eur': 2});
        expect(appStateSettings['cachedCurrencyExchangeDate'], '2026-12-20');
      }
    });

    test('network request is bounded and times out preserving cache', () async {
      final neverCompletes = Completer<http.Response>();
      final client = MockClient((request) => neverCompletes.future);

      final updated = await getExchangeRates(
        client: client,
        timeout: const Duration(milliseconds: 20),
      );

      expect(updated, isFalse);
      expect(appStateSettings['cachedCurrencyExchange'], {'usd': 1, 'eur': 2});
      expect(appStateSettings['cachedCurrencyExchangeDate'], '2026-12-20');
    });

    test('background refresh failures are contained', () async {
      Object? logged;
      await refreshExchangeRatesInBackground(
        fetchRates: () async => throw StateError('offline'),
        onError: (error) => logged = error,
      );
      expect(logged, isA<StateError>());
    });
  });

  group('startup reliability', () {
    testWidgets('local-only startup does not wait for exchange fetch',
        (tester) async {
      final context = await pumpContext(tester);
      final pending = Completer<bool>();
      final completed = await runAllCloudFunctions(
        context,
        localOnlyAndroidOverride: true,
        fetchRates: () => pending.future,
      ).timeout(const Duration(seconds: 1));

      expect(completed, isTrue);
      pending.complete(true);
      await tester.pump();
    });

    test('automatic destructive database cleanup is skipped on local-only',
        () async {
      final calls = <String>[];
      Future<Object?> call(String name) async {
        calls.add(name);
        return true;
      }

      await runAutomaticDatabaseCleanup(
        deleteWanderingTransactions: () => call('transactions'),
        deleteWanderingTitles: () => call('titles'),
        fixDuplicateAssociatedTitles: () => call('duplicates'),
        localOnlyAndroidOverride: true,
      );
      expect(calls, isEmpty);

      await runAutomaticDatabaseCleanup(
        deleteWanderingTransactions: () => call('transactions'),
        deleteWanderingTitles: () => call('titles'),
        fixDuplicateAssociatedTitles: () => call('duplicates'),
        localOnlyAndroidOverride: false,
      );
      expect(calls, ['transactions', 'titles', 'duplicates']);
    });

    test('optional startup task failures do not stop later tasks', () async {
      var reachedNext = false;
      await runOptionalStartupTask('failing', () async {
        throw StateError('boom');
      });
      await runOptionalStartupTask('next', () async {
        reachedNext = true;
      });
      expect(reachedNext, isTrue);
    });

    test('notification initialization failure degrades to no payload',
        () async {
      expect(await initializeNotifications(), isNull);
    });
  });

  group('local-only premium', () {
    bool? originalPremiumPopupEnabled;
    bool? originalTryStoreEnabled;

    setUp(() {
      originalPremiumPopupEnabled = premiumPopupEnabled;
      originalTryStoreEnabled = tryStoreEnabled;
    });

    tearDown(() {
      premiumPopupEnabled = originalPremiumPopupEnabled!;
      tryStoreEnabled = originalTryStoreEnabled!;
    });

    test('premium popups are hidden on local-only builds', () {
      premiumPopupEnabled = true;
      appStateSettings['purchaseID'] = null;
      appStateSettings['previewDemo'] = false;
      expect(hidePremiumPopup(localOnlyAndroidOverride: true), isTrue);
      expect(hidePremiumPopup(localOnlyAndroidOverride: false), isFalse);

      appStateSettings['purchaseID'] = productIDs['lifetime'];
      expect(hidePremiumPopup(localOnlyAndroidOverride: false), isTrue);
    });

    testWidgets('store initialization does not query products on local-only',
        (tester) async {
      final context = await pumpContext(tester);
      premiumPopupEnabled = true;
      storeProducts = {};
      final products = await initializeStoreAndPurchases(
        context: context,
        popRouteWithPurchase: false,
        localOnlyAndroidOverride: true,
      );

      expect(products, isEmpty);
      expect(premiumPopupEnabled, isFalse);
      expect(storeProducts, isEmpty);
    });

    testWidgets('restore purchase action shows local-only info',
        (tester) async {
      await tester.pumpWidget(buildLocalizedApp(Scaffold(
        body: Builder(builder: (c) {
          return TextButton(
            onPressed: () =>
                restorePurchases(c, localOnlyAndroidOverride: true),
            child: const Text('restore'),
          );
        }),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('restore'));
      await tester.pump();

      expect(
        find.text('local-store-info'.tr()),
        findsOneWidget,
      );
    });

    testWidgets('premium banner is hidden on local-only builds',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: PremiumBanner(localOnlyAndroidOverride: true),
        ),
      ));
      expect(find.textContaining('Pro'), findsNothing);
    });

    testWidgets('premium page shows local-only info without store products',
        (tester) async {
      appStateSettings['materialYou'] = false;
      appStateSettings['outlinedIcons'] = false;
      appStateSettings['font'] = 'Inter';
      await tester.pumpWidget(buildLocalizedApp(
        const PremiumPage(
          canDismiss: true,
          popRouteWithPurchase: false,
          localOnlyAndroidOverride: true,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('local-store-info'.tr()), findsOneWidget);
      expect(find.byType(Products), findsNothing);
    });
  });
}
