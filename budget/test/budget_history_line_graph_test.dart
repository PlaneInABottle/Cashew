import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/budgetHistoryLineGraph.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

class _BudgetHistoryHost extends StatefulWidget {
  const _BudgetHistoryHost({
    required this.disableAnimations,
    this.loadAllEvenIfZero = true,
    this.spotsValues = const [
      [10.0, 20.0],
    ],
    this.periodCount = 2,
  });

  final bool disableAnimations;
  final bool loadAllEvenIfZero;
  final List<List<double>> spotsValues;
  final int periodCount;

  @override
  State<_BudgetHistoryHost> createState() => _BudgetHistoryHostState();
}

class _BudgetHistoryHostState extends State<_BudgetHistoryHost> {
  int rebuildCount = 0;

  void rebuild() {
    setState(() {
      rebuildCount++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Budget budget = Budget(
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
    final List<DateTimeRange> dateRanges = [
      for (int i = 0; i < widget.periodCount; i++)
        DateTimeRange(
          start: DateTime(2024, 11 + i, 1),
          end: DateTime(2024, 11 + i, 28),
        ),
    ];
    final List<List<FlSpot>> spots = [
      for (final values in widget.spotsValues)
        [
          for (int i = 0; i < values.length; i++)
            FlSpot(i.toDouble(), values[i]),
        ],
    ];
    final Widget chart = BudgetHistoryLineGraph(
      budget: budget,
      color: Colors.blue,
      dateRanges: dateRanges,
      spots: spots,
      horizontalLineAt: 100,
      extraCategorySpots: const {},
      categoriesMapped: const {},
      loadAllEvenIfZero: widget.loadAllEvenIfZero,
      onTouchedIndex: (_) {},
      setNoPastRegionsAreZero: (_) {},
    );
    return EasyLocalization(
      supportedLocales: const [Locale('en')],
      path: 'assets/translations/generated',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      assetLoader: const FileAssetLoader(),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => Provider<AllWallets>.value(
          value: AllWallets(list: const [], indexedByPk: const {}),
          child: MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 400,
                  child: widget.disableAnimations
                      ? MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            disableAnimations: true,
                          ),
                          child: chart,
                        )
                      : chart,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _settleChart(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 50),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 2),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Map<String, dynamic> defaultSettings = {};

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    defaultSettings = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = jsonDecode(jsonEncode(defaultSettings));
    appStateSettings['selectedWalletPk'] = 'wallet-1';
    appStateSettings['customNumberFormat'] = true;
  });

  Future<void> setPhoneSurface(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('budget history bounds animation and keeps final data',
      (tester) async {
    await setPhoneSurface(tester);
    appStateSettings['batterySaver'] = false;
    await tester.pumpWidget(const _BudgetHistoryHost(disableAnimations: false));
    await _settleChart(tester);

    final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.duration.inMilliseconds, inInclusiveRange(350, 450));
    expect(chart.curve, Curves.easeOutCubic);
    expect(
      chart.data.lineBarsData.first.spots.map((spot) => spot.y).toList(),
      [10.0, 20.0],
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(
      find.descendant(
        of: find.byType(BudgetHistoryLineGraph),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );
  });

  testWidgets('budget history respects reduced motion and battery saver',
      (tester) async {
    await setPhoneSurface(tester);
    for (final bool useBatterySaver in [true, false]) {
      appStateSettings['batterySaver'] = useBatterySaver;
      await tester.pumpWidget(
        _BudgetHistoryHost(disableAnimations: !useBatterySaver),
      );
      await tester.pump();

      final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(chart.duration, Duration.zero);
      expect(chart.curve, Curves.linear);
      expect(
        chart.data.lineBarsData.first.spots.map((spot) => spot.y).toList(),
        [10.0, 20.0],
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('identical rebuild reuses LineChartData and callbacks',
      (tester) async {
    await setPhoneSurface(tester);
    appStateSettings['batterySaver'] = false;
    await tester.pumpWidget(const _BudgetHistoryHost(disableAnimations: false));
    await _settleChart(tester);

    final LineChart chartBefore =
        tester.widget<LineChart>(find.byType(LineChart));
    final LineChartData dataBefore = chartBefore.data;
    final touchCallbackBefore = dataBefore.lineTouchData.touchCallback;
    final titlesCallbackBefore =
        dataBefore.titlesData.bottomTitles.sideTitles.getTitlesWidget;
    final dotPainterBefore = dataBefore.lineBarsData.first.dotData;

    final _BudgetHistoryHostState host = tester.state(
      find.byType(_BudgetHistoryHost),
    );
    host.rebuild();
    await tester.pump();
    await tester.pump();

    final LineChart chartAfter =
        tester.widget<LineChart>(find.byType(LineChart));
    expect(identical(chartAfter.data, dataBefore), isTrue,
        reason: 'identical data should not restart the chart animation');
    expect(
      identical(
          chartAfter.data.lineTouchData.touchCallback, touchCallbackBefore),
      isTrue,
    );
    expect(
      identical(
          chartAfter.data.titlesData.bottomTitles.sideTitles.getTitlesWidget,
          titlesCallbackBefore),
      isTrue,
    );
    expect(
      identical(chartAfter.data.lineBarsData.first.dotData, dotPainterBefore),
      isTrue,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('zero period filtering is preserved', (tester) async {
    await setPhoneSurface(tester);
    appStateSettings['batterySaver'] = true;
    await tester.pumpWidget(
      const _BudgetHistoryHost(
        disableAnimations: true,
        loadAllEvenIfZero: false,
        spotsValues: [
          [0.0, 0.0, 5.0, 0.0],
        ],
        periodCount: 4,
      ),
    );
    await tester.pump();

    final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
    final spots = chart.data.lineBarsData.first.spots;
    expect(spots.map((spot) => spot.x).toList(), [0.0, 1.0, 2.0]);
    expect(spots.map((spot) => spot.y).toList(), [0.0, 5.0, 0.0]);
  });
}
