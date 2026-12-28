import 'package:budget/functions.dart';
import 'package:budget/pages/aboutPage.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/homePage/homePage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/ratingPopup.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
    appStateSettings['materialYou'] = false;
    appStateSettings['outlinedIcons'] = false;
    appStateSettings['batterySaver'] = true;
    appStateSettings['numLogins'] = 12;
    appStateSettings['dismissedStoreRating'] = false;
    appStateSettings['openedStoreRating'] = false;
    appStateSettings['showFAQAndHelpLink'] = true;
  });

  Widget buildApp(Widget home) {
    return EasyLocalization(
      key: const ValueKey('easy-en-ui'),
      supportedLocales: const [Locale('en')],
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

  test('online UI eligibility follows the local-only Android policy', () async {
    expect(
        await shareFeedback('test', 'rating',
            selectedStars: 5, localOnlyAndroidOverride: true),
        isFalse);
    expect(appStateSettings['submittedFeedback'], isNull);
    expect(onlineUiEnabled(localOnlyAndroidOverride: true), isFalse);
    expect(onlineUiEnabled(localOnlyAndroidOverride: false), isTrue);
  });

  testWidgets('about links hide only feedback and keep dividers tight',
      (tester) async {
    await tester.pumpWidget(buildApp(Scaffold(
      body: AboutLinks(
        containerColor: Colors.white,
        localOnlyAndroidOverride: true,
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('feedback'.tr()), findsNothing);
    expect(find.text('privacy-policy'.tr()), findsOneWidget);
    expect(find.text('delete-all-data'.tr()), findsOneWidget);
    expect(find.byType(HorizontalBreak), findsNWidgets(6));

    await tester.pumpWidget(buildApp(Scaffold(
      body: AboutLinks(
        containerColor: Colors.white,
        localOnlyAndroidOverride: false,
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('feedback'.tr()), findsOneWidget);
    expect(find.byType(HorizontalBreak), findsNWidgets(7));
  });

  testWidgets('cloud erase option is hidden but local erase remains',
      (tester) async {
    await tester.pumpWidget(buildApp(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              deleteAllDataFlow(context, localOnlyAndroidOverride: true),
          child: const Text('open-delete'),
        ),
      ),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open-delete'));
    await tester.pumpAndSettle();

    expect(find.text('erase-everything'.tr()), findsOneWidget);
    expect(find.text('erase-synced-data-and-cloud-backups'.tr()), findsNothing);
    expect(find.text('erase'.tr()), findsOneWidget);
    expect(find.text('cancel'.tr()), findsOneWidget);
  });

  testWidgets('home rating prompt is hidden on local-only builds',
      (tester) async {
    await tester.pumpWidget(buildApp(const Scaffold(
      body: HomePageRatingBox(localOnlyAndroidOverride: true),
    )));
    await tester.pumpAndSettle();

    expect(find.text('enjoying-cashew-question'.tr()), findsNothing);
    expect(find.text('rate'.tr()), findsNothing);
  });

  testWidgets('home rating prompt still shows when online', (tester) async {
    await tester.pumpWidget(buildApp(const Scaffold(
      body: HomePageRatingBox(localOnlyAndroidOverride: false),
    )));
    await tester.pumpAndSettle();

    expect(find.text('enjoying-cashew-question'.tr()), findsOneWidget);
  });

  testWidgets('rating popup renders nothing on local-only builds',
      (tester) async {
    await tester.pumpWidget(buildApp(const Scaffold(
      body: RatingPopup(localOnlyAndroidOverride: true),
    )));
    await tester.pumpAndSettle();

    expect(find.text('rate-app'.tr(namedArgs: {'app': globalAppName})),
        findsNothing);
  });
}
