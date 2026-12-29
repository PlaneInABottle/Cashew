import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/bottomNavBar.dart';
import 'package:budget/widgets/fab.dart';
import 'package:budget/widgets/framework/navigation_bar/navigation_bar.dart'
    as app_nav;
import 'package:budget/widgets/navigationFramework.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

Widget _buildApp(Widget home) {
  return EasyLocalization(
    key: const ValueKey('home-add-action-test'),
    supportedLocales: const [Locale('en')],
    path: 'assets/translations/generated',
    fallbackLocale: const Locale('en'),
    startLocale: const Locale('en'),
    saveLocale: false,
    assetLoader: const FileAssetLoader(),
    useFallbackTranslations: true,
    child: Builder(
      builder: (context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: context.locale,
        supportedLocales: context.supportedLocales,
        localizationsDelegates: context.localizationDelegates,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF008577),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: home,
      ),
    ),
  );
}

Widget _compactShell({required int pageIndex, Widget? contextualFab}) {
  return Stack(
    children: [
      Scaffold(
        body: Column(
          children: [
            SizedBox(
              key: const Key('compact-home-chart'),
              width: double.infinity,
              height: 200,
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (int i = 0; i < 40; i++)
                      SizedBox(
                        key: Key('transaction-amount-$i'),
                        height: 44,
                        child: Text('Amount $i'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomNavBar(
          currentNavigationStackedIndex: pageIndex,
          onChanged: (_) {},
        ),
      ),
      if (contextualFab != null)
        Align(
          alignment: AlignmentDirectional.bottomEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 15, bottom: 95),
            child: contextualFab,
          ),
        ),
      PageGenericAddAction(currentPage: pageIndex),
    ],
  );
}

Widget _wideShell({required int pageIndex}) {
  return Stack(children: [
    const Scaffold(body: SizedBox.expand()),
    PageGenericAddAction(currentPage: pageIndex),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    defaults = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = jsonDecode(jsonEncode(defaults)) as Map<String, dynamic>;
    appStateSettings['materialYou'] = true;
    appStateSettings['outlinedIcons'] = false;
    appStateSettings['batterySaver'] = true;
    appStateSettings['appAnimations'] = AppAnimations.all.index;
    appStateSettings['expandedNavigationSidebar'] = false;
  });

  Future<void> setCompactPhoneSurface(WidgetTester tester,
      {double bottomInset = 0}) async {
    tester.view.physicalSize = const Size(411, 891);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = FakeViewPadding(bottom: bottomInset);
    tester.view.viewPadding = FakeViewPadding(bottom: bottomInset);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
  }

  Future<void> setWideSurface(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('compact Home navigation uses floating add action above bottom bar',
      (tester) async {
    await setCompactPhoneSurface(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_buildApp(_compactShell(pageIndex: 0)));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Add Transaction'), findsOneWidget);
    expect(find.bySemanticsLabel('Add Transaction'), findsOneWidget);
    final addSemantics =
        tester.getSemantics(find.bySemanticsLabel('Add Transaction'));
    expect(
        addSemantics.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(find.byType(AddFAB), findsOneWidget);
    expect(
      find.descendant(
          of: find.byType(BottomNavBar), matching: find.byType(AddFAB)),
      findsNothing,
    );

    final bodyRect =
        tester.getRect(find.byKey(const Key('compact-home-chart')));
    final navRect = tester.getRect(find.byType(BottomNavBar));
    final addRect = tester.getRect(find.byType(AddFAB));
    expect(bodyRect.width, 411);
    expect(bodyRect.height, 200);
    expect(navRect.height, lessThanOrEqualTo(81));
    expect(addRect.width, 60);
    expect(addRect.height, 60);
    expect(addRect.right, 411 - 15);
    expect(navRect.top - addRect.bottom, 15);
    expect(addRect.left, greaterThanOrEqualTo(navRect.left));
    expect(addRect.right, lessThanOrEqualTo(navRect.right));
    expect(addRect.top, greaterThanOrEqualTo(bodyRect.bottom));

    final destinations = find.byType(app_nav.NavigationDestination);
    expect(destinations, findsNWidgets(4));
    final tabRects = [
      for (int i = 0; i < 4; i++) tester.getRect(destinations.at(i)),
    ];
    for (final rect in tabRects) {
      expect(rect.width, moreOrLessEquals(411 / 4));
    }

    final fab = tester.widget<FAB>(
      find.descendant(of: find.byType(AddFAB), matching: find.byType(FAB)),
    );
    expect(fab.tooltip, 'Add Transaction');
    expect(fab.fabSize, 60);
    expect(fab.borderRadius, 18);
    expect(fab.onLongPress, isNotNull);
    expect(fab.openPage, isA<AddTransactionPage>());
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('add action stays consistent across compact navigation tabs',
      (tester) async {
    await setCompactPhoneSurface(tester);
    for (final pageIndex in [0, 1, 2, 14]) {
      await tester.pumpWidget(
        _buildApp(_compactShell(pageIndex: pageIndex)),
      );
      await tester.pumpAndSettle();
      final navRect = tester.getRect(find.byType(BottomNavBar));
      final addRect = tester.getRect(find.byType(AddFAB));
      expect(find.byTooltip('Add Transaction'), findsOneWidget);
      expect(addRect.width, 60);
      expect(addRect.height, 60);
      expect(addRect.right, 411 - 15);
      expect(navRect.top - addRect.bottom, 15);
      expect(
        find.descendant(
            of: find.byType(BottomNavBar), matching: find.byType(AddFAB)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('compact extended and More pages hide generic add action',
      (tester) async {
    await setCompactPhoneSurface(tester);
    for (final pageIndex in [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 16, 17]) {
      await tester.pumpWidget(
        _buildApp(_compactShell(pageIndex: pageIndex)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AddFAB), findsNothing);
      expect(find.byTooltip('Add Transaction'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('extended page keeps its contextual add action without duplicate',
      (tester) async {
    await setCompactPhoneSurface(tester);
    await tester.pumpWidget(_buildApp(_compactShell(
      pageIndex: 5,
      contextualFab: AddFAB(
        tooltip: 'Add Subscription',
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Add Subscription'), findsOneWidget);
    expect(find.byTooltip('Add Transaction'), findsNothing);
    expect(
      find.descendant(
          of: find.byType(BottomNavBar), matching: find.byType(AddFAB)),
      findsNothing,
    );
    expect(
      find.descendant(
          of: find.byType(PageGenericAddAction),
          matching: find.byType(AddFAB)),
      findsNothing,
    );
    expect(find.byType(AddFAB), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'wide floating add action is gated and hidden under pushed routes',
      (tester) async {
    await setWideSurface(tester);

    for (final pageIndex in [0, 1, 2, 14]) {
      await tester.pumpWidget(_buildApp(_wideShell(pageIndex: pageIndex)));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add Transaction'), findsOneWidget);
      expect(find.byType(AddFAB), findsOneWidget);
      final addRect = tester.getRect(find.byType(AddFAB));
      expect(addRect.width, 70);
      expect(addRect.height, 70);
      expect(addRect.right, 1200 - 15);
      expect(addRect.bottom, 800 - 15);
      expect(tester.takeException(), isNull);
    }

    for (final pageIndex in [3, 4, 5, 7, 9, 15]) {
      await tester.pumpWidget(_buildApp(_wideShell(pageIndex: pageIndex)));
      await tester.pumpAndSettle();
      expect(find.byType(AddFAB), findsNothing);
      expect(find.byTooltip('Add Transaction'), findsNothing);
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(_buildApp(_wideShell(pageIndex: 0)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add Transaction'), findsOneWidget);

    final navigator =
        Navigator.of(tester.element(find.byType(PageGenericAddAction)));
    navigator.push(MaterialPageRoute(
      builder: (_) => Scaffold(
        body: Stack(
          children: [
            const SizedBox.expand(),
            Align(
              alignment: Alignment.bottomRight,
              child: AddFAB(
                tooltip: 'Add Subscription',
              ),
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Add Transaction'), findsNothing);
    expect(find.byTooltip('Add Subscription'), findsOneWidget);
    expect(find.byType(AddFAB, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact iOS navigation keeps floating add action above bottom bar',
      (tester) async {
    appStateSettings['iOSEmulate'] = true;
    await setCompactPhoneSurface(tester, bottomInset: 24);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_buildApp(_compactShell(pageIndex: 0)));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Add Transaction'), findsOneWidget);
    final navRect = tester.getRect(find.byType(BottomNavBar));
    final addRect = tester.getRect(find.byType(AddFAB));
    expect(addRect.width, 60);
    expect(addRect.height, 60);
    expect(addRect.right, 411 - 15);
    expect(addRect.bottom, lessThanOrEqualTo(navRect.top - 15));
    expect(addRect.left, greaterThanOrEqualTo(navRect.left));
    expect(
      find.descendant(
          of: find.byType(BottomNavBar), matching: find.byType(AddFAB)),
      findsNothing,
    );
    final tabs = find.byType(NavBarIcon);
    expect(tabs, findsNWidgets(4));
    final tabRects = [for (int i = 0; i < 4; i++) tester.getRect(tabs.at(i))];
    for (final rect in tabRects) {
      expect(rect.width, moreOrLessEquals(tabRects.first.width));
    }
    expect(tester.takeException(), isNull);
    semantics.dispose();

    await tester.pumpWidget(_buildApp(_compactShell(pageIndex: 5)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add Transaction'), findsNothing);
    expect(find.byType(AddFAB), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
