import 'dart:convert';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/pages/pastBudgetsPage.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/foreignExpense.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/budgetHistoryLineGraph.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/foreignExpense.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/iconButtonScaled.dart';
import 'package:budget/widgets/lineGraph.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

const Color _testAccent = Color(0xFF008577);

double _linearChannel(int channel) {
  final value = channel / 255.0;
  return value <= 0.04045
      ? value / 12.92
      : ((value + 0.055) / 1.055) *
          ((value + 0.055) / 1.055) *
          ((value + 0.055) / 1.055);
}

double _relativeLuminance(Color color) {
  final opaque = Color.alphaBlend(color, Colors.white);
  final red = (opaque.value >> 16) & 0xFF;
  final green = (opaque.value >> 8) & 0xFF;
  final blue = opaque.value & 0xFF;
  return 0.2126 * _linearChannel(red) +
      0.7152 * _linearChannel(green) +
      0.0722 * _linearChannel(blue);
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = _relativeLuminance(foreground);
  final backgroundLuminance = _relativeLuminance(background);
  final lighter = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final darker = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}

ThemeData _darkTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    fontFamily: appStateSettings['font'],
    fontFamilyFallback: const ['Inter'],
    colorScheme: getColorScheme(Brightness.dark),
    useMaterial3: true,
    applyElevationOverlayColor: false,
    typography: Typography.material2014(),
  );
  return generateThemeDataWithExtension(
    themeData: base,
    brightness: Brightness.dark,
    accentColor: _testAccent,
  );
}

TextFont _titleTextFont(Widget widget) {
  if (widget is TextFont) return widget;
  if (widget is Padding) return _titleTextFont(widget.child!);
  if (widget is MediaQuery) return _titleTextFont(widget.child);
  if (widget is SizedBox)
    return _titleTextFont(widget.child ?? const TextFont(text: ''));
  if (widget is Align)
    return _titleTextFont(widget.child ?? const TextFont(text: ''));
  throw StateError('Unexpected title widget: $widget');
}

class _CountingFinanceDatabase extends FinanceDatabase {
  _CountingFinanceDatabase() : super(NativeDatabase.memory());
  int budgetRangeCalls = 0;
  int categoryRangeCalls = 0;

  @override
  Stream<double?> watchTotalSpentInTimeRangeFromCategories({
    required AllWallets allWallets,
    required DateTime start,
    required DateTime end,
    required List<String>? categoryFks,
    required List<String>? categoryFksExclude,
    required List<BudgetTransactionFilters>? budgetTransactionFilters,
    required List<String>? memberTransactionFilters,
    bool allCashFlow = false,
    String? onlyShowTransactionsBelongingToBudgetPk,
    Budget? budget,
  }) {
    if (categoryFks != null && categoryFks.length == 1) {
      categoryRangeCalls++;
    } else {
      budgetRangeCalls++;
    }
    return super.watchTotalSpentInTimeRangeFromCategories(
      allWallets: allWallets,
      start: start,
      end: end,
      categoryFks: categoryFks,
      categoryFksExclude: categoryFksExclude,
      budgetTransactionFilters: budgetTransactionFilters,
      memberTransactionFilters: memberTransactionFilters,
      allCashFlow: allCashFlow,
      onlyShowTransactionsBelongingToBudgetPk:
          onlyShowTransactionsBelongingToBudgetPk,
      budget: budget,
    );
  }
}

Widget _buildApp(
  Widget home, {
  ThemeData? theme,
  bool useDark = false,
  double? textScaleFactor,
}) {
  return EasyLocalization(
    key: ValueKey('ui-polish-${useDark ? 'dark' : 'light'}'),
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
        theme: theme ??
            ThemeData(
                colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: textScaleFactor == null
                ? MediaQuery.textScalerOf(context)
                : TextScaler.linear(textScaleFactor),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaults;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    defaults = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = jsonDecode(jsonEncode(defaults)) as Map<String, dynamic>;
    appStateSettings['materialYou'] = true;
    appStateSettings['accentSystemColor'] = false;
    appStateSettings['accentColor'] = toHexString(_testAccent);
    appStateSettings['outlinedIcons'] = false;
    appStateSettings['batterySaver'] = true;
  });

  testWidgets(
      'page framework keeps full long titles, clamps text scale and labels back',
      (tester) async {
    const longTitle = 'Household Groceries and Bills';
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _buildApp(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('open-page'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PageFramework(
                        title: longTitle,
                        slivers: [
                          SliverToBoxAdapter(child: SizedBox(height: 400))
                        ],
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
        textScaleFactor: 2.0,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-page')));
    await tester.pumpAndSettle();

    expect(find.text(longTitle), findsOneWidget);
    expect(find.text('Household'), findsNothing);
    final titleContext = tester.element(find.text(longTitle));
    final double scaled = MediaQuery.textScalerOf(titleContext).scale(22);
    expect(scaled, greaterThan(22));
    expect(scaled, lessThanOrEqualTo(22 * 1.3 + 0.001));
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('page framework reserves bottom clearance for the FAB',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_buildApp(
      const PageFramework(
        title: 'Budget',
        floatingActionButton: SizedBox(width: 60, height: 60),
        slivers: [SliverToBoxAdapter(child: SizedBox(height: 200))],
      ),
    ));
    await tester.pump();
    final spacer = tester.widget<SizedBox>(
      find.byKey(const Key('page-framework-bottom-spacer')),
    );
    expect(spacer.height, greaterThanOrEqualTo(90));
  });

  testWidgets('ButtonIcon exposes tooltip, semantics and a usable target',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: Center(
          child: ButtonIcon(
            size: 48,
            tooltip: 'Add item',
            icon: Icons.add,
            onTap: () => taps++,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byTooltip('Add item'), findsOneWidget);
    expect(find.bySemanticsLabel('Add item'), findsOneWidget);
    final size = tester.getSize(find.byType(ButtonIcon));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.tap(find.byType(ButtonIcon));
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('history arrows and filter chips expose usable tap targets',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    var arrowTaps = 0;
    var chipTaps = 0;
    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: Column(
          children: [
            IconButtonScaled(
              tooltip: 'Previous page',
              minimumTapTargetSize: 48,
              iconData: Icons.chevron_left,
              iconSize: 18,
              scale: 1,
              onTap: () => arrowTaps++,
            ),
            AppliedFilterChip(
              label: 'Food',
              openFiltersSelection: () => chipTaps++,
            ),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(tester.getSize(find.byType(IconButtonScaled)).shortestSide,
        greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byType(AppliedFilterChip)).height,
        greaterThanOrEqualTo(48));
    expect(find.bySemanticsLabel('Previous page'), findsOneWidget);
    expect(find.bySemanticsLabel('Food'), findsOneWidget);
    await tester.tap(find.byType(IconButtonScaled));
    await tester.tap(find.byType(AppliedFilterChip));
    expect(arrowTaps, 1);
    expect(chipTaps, 1);
    semantics.dispose();
  });

  testWidgets('popup extra action exposes tooltip and usable target',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: Center(
          child: OutsideExtraWidgetIconButton(
            iconData: Icons.edit,
            tooltip: 'Edit account',
            onPressed: () => taps++,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byTooltip('Edit account'), findsOneWidget);
    expect(
        tester.getSize(find.byType(OutsideExtraWidgetIconButton)).shortestSide,
        greaterThanOrEqualTo(48));
    await tester.tap(find.byType(OutsideExtraWidgetIconButton));
    expect(taps, 1);
  });

  testWidgets('FX controls use usable targets', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appStateSettings['cachedCurrencyExchange'] = {'usd': 1, 'eur': 2, 'try': 4};
    appStateSettings['cachedCurrencyExchangeDate'] = '2026-12-20';
    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ForeignExpenseSection(
            walletCurrency: 'try',
            decimals: 2,
            initialAmount: 100,
            expense: null,
            onChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('fx-add-action'))).height,
        greaterThanOrEqualTo(48));

    await tester.pumpWidget(_buildApp(
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ForeignExpenseSection(
            walletCurrency: 'try',
            decimals: 2,
            initialAmount: 100,
            expense: ForeignExpense(
              foreignCurrency: 'eur',
              walletCurrency: 'try',
              foreignAmount: 10,
              walletAmount: 20,
              quoteAmount: 20,
              rate: 2,
              capturedAt: DateTime(2026, 12, 20),
              rateDate: '2026-12-20',
              confirmedAt: null,
            ),
            onChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
        tester.getSize(find.byKey(const Key('fx-expand-button'))).shortestSide,
        greaterThanOrEqualTo(48));
    expect(find.byTooltip('Show details'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('fx-card-enter-bank'))).height,
        greaterThanOrEqualTo(48));
  });

  testWidgets('dark chart axes are readable and charts have semantic labels',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    final theme = _darkTheme();
    final allWallets = AllWallets(list: const [], indexedByPk: const {});
    final budget = Budget(
      budgetPk: 'budget-1',
      name: 'Food',
      amount: 100,
      startDate: DateTime(2024, 11, 1),
      endDate: DateTime(2024, 12, 31),
      income: false,
      archived: false,
      addedTransactionsOnly: false,
      periodLength: 1,
      reoccurrence: BudgetReoccurence.monthly,
      dateCreated: DateTime(2024, 1, 1),
      pinned: false,
      order: 0,
      walletFk: 'wallet-1',
      isAbsoluteSpendingLimit: false,
    );

    await tester.pumpWidget(_buildApp(
      Builder(
        builder: (context) => Provider<AllWallets>.value(
          value: allWallets,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: 360,
                    child: BudgetHistoryLineGraph(
                      budget: budget,
                      color: Colors.teal,
                      dateRanges: [
                        DateTimeRange(
                          start: DateTime(2024, 11, 1),
                          end: DateTime(2024, 11, 28),
                        ),
                        DateTimeRange(
                          start: DateTime(2024, 12, 1),
                          end: DateTime(2024, 12, 28),
                        ),
                      ],
                      spots: [
                        [const FlSpot(0, 10), const FlSpot(1, 20)],
                      ],
                      horizontalLineAt: 100,
                      extraCategorySpots: const {},
                      categoriesMapped: const {},
                      loadAllEvenIfZero: true,
                      onTouchedIndex: (_) {},
                      setNoPastRegionsAreZero: (_) {},
                    ),
                  ),
                  SizedBox(
                    width: 360,
                    child: LineChartWrapper(
                      points: [
                        [Pair(0, 0), Pair(2, 100)],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      theme: theme,
      useDark: true,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
        find.bySemanticsLabel(RegExp('Budget History: Food')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Spending Graph')), findsOneWidget);

    final charts =
        tester.widgetList<LineChart>(find.byType(LineChart)).toList();
    expect(charts.length, 2);
    final background = theme.colorScheme.background;
    for (final chart in charts) {
      final leftTitles = chart.data.titlesData.leftTitles.sideTitles;
      final bottomTitles = chart.data.titlesData.bottomTitles.sideTitles;
      final leftMeta = TitleMeta(
        min: 0,
        max: 200,
        parentAxisSize: 200,
        axisPosition: 0,
        appliedInterval: 25,
        sideTitles: leftTitles,
        formattedValue: '0',
        axisSide: AxisSide.left,
      );
      final bottomMeta = TitleMeta(
        min: 0,
        max: 2,
        parentAxisSize: 200,
        axisPosition: 0,
        appliedInterval: 1,
        sideTitles: bottomTitles,
        formattedValue: '0',
        axisSide: AxisSide.bottom,
      );
      final leftValue = chart.data.minY == 0 ? 0.0 : 50.0;
      final leftWidget = leftTitles.getTitlesWidget(leftValue, leftMeta);
      final bottomWidget = bottomTitles.getTitlesWidget(0.0, bottomMeta);
      for (final widget in [leftWidget, bottomWidget]) {
        if (widget is SizedBox) continue;
        final font = _titleTextFont(widget);
        final effective = Color.alphaBlend(font.textColor!, background);
        expect(
            _contrastRatio(effective, background), greaterThanOrEqualTo(4.5));
      }
    }
    semantics.dispose();
  });

  testWidgets('clearing watched categories reloads past budget streams',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    appStateSettings['selectedWalletPk'] = 'wallet-1';
    appStateSettings['watchedCategoriesOnBudget'] = {
      'budget-1': ['cat-1']
    };
    appStateSettings['customNumberFormat'] = true;

    late _CountingFinanceDatabase db;
    late AllWallets allWallets;
    await tester.runAsync(() async {
      db = _CountingFinanceDatabase();
      database = db;
      await db.into(db.wallets).insert(WalletsCompanion.insert(
            walletPk: const Value('wallet-1'),
            name: 'Cash',
            order: 0,
            currency: const Value('usd'),
            decimals: const Value(2),
          ));
      await db.into(db.categories).insert(CategoriesCompanion.insert(
            categoryPk: const Value('cat-1'),
            name: 'Food',
            order: 0,
          ));
      await db.into(db.categories).insert(CategoriesCompanion.insert(
            categoryPk: const Value('cat-2'),
            name: 'Transport',
            order: 1,
          ));
      await db.into(db.budgets).insert(BudgetsCompanion.insert(
            budgetPk: const Value('budget-1'),
            name: 'Food Budget',
            amount: 100,
            startDate: DateTime(2024, 1, 1),
            endDate: DateTime(2024, 12, 31),
            periodLength: 1,
            reoccurrence: const Value(BudgetReoccurence.monthly),
            order: 0,
            walletFk: const Value('wallet-1'),
          ));
      final wallets = await db.getAllWallets();
      allWallets = AllWallets(
        list: wallets,
        indexedByPk: {for (final wallet in wallets) wallet.walletPk: wallet},
      );
    });

    await tester.pumpWidget(_buildApp(
      Builder(
        builder: (context) => Provider<AllWallets>.value(
          value: allWallets,
          child: const PastBudgetsPage(budgetPk: 'budget-1'),
        ),
      ),
    ));
    for (int i = 0; i < 8; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(db.budgetRangeCalls, 8);
    expect(db.categoryRangeCalls, 8);

    await tester.tap(find.byTooltip('Watch Categories'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Clear'), findsOneWidget);
    await tester.tap(find.text('Clear'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(db.budgetRangeCalls, 16,
        reason: 'clearing watched categories should reload budget totals');
    expect(db.categoryRangeCalls, 8);
    expect(appStateSettings['watchedCategoriesOnBudget']['budget-1'], isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
  });
}
