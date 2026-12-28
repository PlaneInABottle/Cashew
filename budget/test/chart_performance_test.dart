import 'package:budget/database/tables.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/lineGraph.dart';
import 'package:budget/widgets/pieChart.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    appStateSettings = await getDefaultPreferences();
    database = FinanceDatabase(NativeDatabase.memory());
  });

  tearDownAll(() async {
    await database.close();
  });

  setUp(() {
    appStateSettings['batterySaver'] = false;
  });

  Widget buildApp({required Widget home}) {
    return MaterialApp(home: home);
  }

  TransactionCategory makeCategory(
    String pk,
    String colour,
    String emoji,
  ) {
    return TransactionCategory(
      categoryPk: pk,
      name: pk,
      colour: colour,
      iconName: 'category.png',
      emojiIconName: emoji,
      dateCreated: DateTime(2024),
      order: 0,
      income: false,
    );
  }

  List<CategoryWithTotal> makePieData() {
    return [
      CategoryWithTotal(
        category: makeCategory('cat0', '4CAF50', '🍔'),
        total: 60,
      ),
      CategoryWithTotal(
        category: makeCategory('cat1', 'F44336', '🚗'),
        total: 30,
      ),
      CategoryWithTotal(
        category: makeCategory('cat2', '2196F3', '🏠'),
        total: 10,
      ),
    ];
  }

  Widget pieHome({
    Key? key,
    GlobalKey<PieChartDisplayState>? stateKey,
    List<CategoryWithTotal>? data,
    required Function(String, TransactionCategory?) onSelected,
    bool disableAnimations = false,
  }) {
    return Builder(
      builder: (context) {
        final Widget chart = Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: PieChartDisplay(
                key: stateKey ?? key,
                data: data ?? makePieData(),
                totalSpent: 100,
                setSelectedCategory: onSelected,
              ),
            ),
          ),
        );
        if (!disableAnimations) return chart;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: chart,
        );
      },
    );
  }

  Widget lineHome({bool disableAnimations = false}) {
    final List<Pair> points = [
      Pair(0, 0),
      Pair(1, 10),
      Pair(2, 20),
    ];
    final Widget chart = Provider<AllWallets>.value(
      value: AllWallets(list: const [], indexedByPk: const {}),
      child: Scaffold(
        body: SizedBox(
          width: 400,
          child: LineChartWrapper(points: [points]),
        ),
      ),
    );
    return Builder(
      builder: (context) {
        if (!disableAnimations) return chart;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: chart,
        );
      },
    );
  }

  Future<void> setPhoneSurface(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
      'pie chart entrance settles within a bounded reveal and shows badges',
      (tester) async {
    final calls = <String>[];
    int pieDisplayBuilds = 0;
    final RebuildDirtyWidgetCallback? previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
      if (element.widget is PieChartDisplay) {
        pieDisplayBuilds++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);

    await tester.pumpWidget(
      buildApp(
        home: pieHome(onSelected: (pk, category) => calls.add(pk)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    final int buildsAtSettle = pieDisplayBuilds;
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(buildsAtSettle, lessThanOrEqualTo(2),
        reason: 'pie entrance rebuilt $buildsAtSettle times');
    final Iterable<AnimatedScale> badgeScales =
        tester.widgetList<AnimatedScale>(find.descendant(
      of: find.byType(PieChartDisplay),
      matching: find.byType(AnimatedScale),
    ));
    expect(badgeScales.length, 3);
    expect(badgeScales.every((badge) => badge.scale > 0), isTrue,
        reason: 'all pie badges should be visible without delayed setState');

    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(pieDisplayBuilds, buildsAtSettle,
        reason: 'pie chart must not keep rebuilding while idle');
    expect(calls, isEmpty);
  });

  testWidgets('pie chart uses a short transition duration', (tester) async {
    await tester.pumpWidget(
      buildApp(home: pieHome(onSelected: (pk, category) {})),
    );
    await tester.pump();
    final PieChart chart = tester.widget<PieChart>(find.byType(PieChart));
    expect(chart.duration.inMilliseconds, inInclusiveRange(350, 450));
    expect(chart.curve, isNot(const ElasticOutCurve(0.6)));
  });

  testWidgets('pie touch dedupes repeated callbacks and guards bad indices',
      (tester) async {
    final List<String> calls = [];
    final GlobalKey<PieChartDisplayState> stateKey =
        GlobalKey<PieChartDisplayState>();
    await tester.pumpWidget(
      buildApp(
        home: pieHome(
          stateKey: stateKey,
          onSelected: (pk, category) => calls.add(pk),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump();

    final PieChart chart = tester.widget<PieChart>(find.byType(PieChart));
    final BaseTouchCallback<PieTouchResponse> callback =
        chart.data.pieTouchData.touchCallback!;
    PieTouchResponse responseFor(int index) {
      return PieTouchResponse(
        PieTouchedSection(PieChartSectionData(), index, 0, 0),
      );
    }

    callback(FlTapDownEvent(TapDownDetails()), responseFor(0));
    await tester.pump();
    expect(calls, ['cat0']);
    expect(stateKey.currentState!.touchedIndex, 0);

    callback(
        FlLongPressMoveUpdate(LongPressMoveUpdateDetails()), responseFor(0));
    callback(
        FlLongPressMoveUpdate(LongPressMoveUpdateDetails()), responseFor(0));
    await tester.pump();
    expect(calls, ['cat0'],
        reason: 'repeated move updates on the same section must not refire');

    callback(
        FlLongPressMoveUpdate(LongPressMoveUpdateDetails()), responseFor(1));
    callback(
        FlLongPressMoveUpdate(LongPressMoveUpdateDetails()), responseFor(1));
    await tester.pump();
    expect(calls, ['cat0', 'cat1']);

    callback(
        FlLongPressMoveUpdate(LongPressMoveUpdateDetails()), responseFor(99));
    callback(FlTapDownEvent(TapDownDetails()), responseFor(-1));
    await tester.pump();
    expect(calls, ['cat0', 'cat1']);
    expect(stateKey.currentState!.touchedIndex, 1,
        reason: 'invalid indices must not crash or drop selection');

    callback(FlTapDownEvent(TapDownDetails()), responseFor(1));
    await tester.pump();
    expect(calls, ['cat0', 'cat1', '-1']);
    expect(stateKey.currentState!.touchedIndex, -1);

    stateKey.currentState!.setTouchedCategoryPk('cat2');
    await tester.pump();
    expect(stateKey.currentState!.touchedIndex, 2);
    stateKey.currentState!.setTouchedIndex(99);
    await tester.pump();
    expect(stateKey.currentState!.touchedIndex, -1);

    // Selection survives a parent rebuild while the category remains present.
    stateKey.currentState!.setTouchedIndex(1);
    await tester.pump();
    await tester.pumpWidget(
      buildApp(
        home: pieHome(
          stateKey: stateKey,
          data: makePieData()..removeAt(0),
          onSelected: (pk, category) => calls.add(pk),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump();
    expect(stateKey.currentState!.touchedIndex, 0);
  });

  testWidgets('pie chart respects reduced motion and battery saver',
      (tester) async {
    for (final bool useBatterySaver in [true, false]) {
      appStateSettings['batterySaver'] = useBatterySaver;
      await tester.pumpWidget(
        buildApp(
          home: pieHome(
            onSelected: (pk, category) {},
            disableAnimations: !useBatterySaver,
          ),
        ),
      );
      await tester.pump();
      final PieChart chart = tester.widget<PieChart>(find.byType(PieChart));
      expect(chart.duration, Duration.zero);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('pie chart disposes safely during reveal', (tester) async {
    await tester.pumpWidget(
      buildApp(home: pieHome(onSelected: (pk, category) {})),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('line chart entrance settles quickly and does not rebuild idle',
      (tester) async {
    await setPhoneSurface(tester);
    int lineStateBuilds = 0;
    final RebuildDirtyWidgetCallback? previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
      if (element.widget.runtimeType.toString() == '_LineChart') {
        lineStateBuilds++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);

    await tester.pumpWidget(buildApp(home: lineHome()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    final int buildsAtSettle = lineStateBuilds;
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(buildsAtSettle, lessThanOrEqualTo(2),
        reason: 'line entrance rebuilt $buildsAtSettle times');
    final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.duration.inMilliseconds, inInclusiveRange(350, 450));
    expect(chart.curve, isNot(Curves.fastLinearToSlowEaseIn));
    expect(chart.data.minX, 0);
    expect(chart.data.maxX, 2);
    expect(chart.data.maxY, 20);
    expect(chart.data.minY, closeTo(0, 0.00001));

    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(lineStateBuilds, buildsAtSettle,
        reason: 'line chart must not keep rebuilding while idle');
  });

  testWidgets('line chart respects reduced motion and battery saver',
      (tester) async {
    await setPhoneSurface(tester);
    for (final bool useBatterySaver in [true, false]) {
      appStateSettings['batterySaver'] = useBatterySaver;
      await tester.pumpWidget(
        buildApp(
          home: lineHome(disableAnimations: !useBatterySaver),
        ),
      );
      await tester.pump();
      final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(chart.duration, Duration.zero);
      expect(chart.curve, Curves.linear);
      expect(chart.data.minX, 0);
      expect(chart.data.maxX, 2);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('line touch ignores empty or missing bar spots', (tester) async {
    await setPhoneSurface(tester);
    appStateSettings['batterySaver'] = true;
    await tester.pumpWidget(buildApp(home: lineHome()));
    await tester.pump();
    final LineChart chart = tester.widget<LineChart>(find.byType(LineChart));
    final BaseTouchCallback<LineTouchResponse> callback =
        chart.data.lineTouchData.touchCallback!;
    callback(FlTapDownEvent(TapDownDetails()), const LineTouchResponse(null));
    callback(FlTapDownEvent(TapDownDetails()), LineTouchResponse([]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('line chart disposes safely before the entrance frame',
      (tester) async {
    await setPhoneSurface(tester);
    await tester.pumpWidget(buildApp(home: lineHome()));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
