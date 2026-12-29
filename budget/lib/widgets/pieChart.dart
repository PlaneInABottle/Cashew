import 'dart:convert';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/pinWheelReveal.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/functions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class CategoryTotal {
  CategoryTotal(
    this.categoryPk,
    this.total,
  );

  String categoryPk;
  double total;
}

class CategoryTotalDetailed {
  CategoryTotalDetailed(this.categoryPk, this.total, this.categoryDetails);

  String categoryPk;
  double total;
  TransactionCategory categoryDetails;
}

Future<List<CategoryTotalDetailed>> getCategoryDetails(
    List<CategoryTotal> data) async {
  List<CategoryTotalDetailed> output = [];
  for (CategoryTotal element in data) {
    output.add(
      CategoryTotalDetailed(
        element.categoryPk,
        element.total,
        await database.getCategoryInstance(element.categoryPk),
      ),
    );
  }
  return output;
}

class EmptyPieChart extends StatelessWidget {
  const EmptyPieChart({super.key});

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}

class PieChartWrapper extends StatelessWidget {
  const PieChartWrapper({
    Key? key,
    required this.data,
    required this.totalSpent,
    required this.setSelectedCategory,
    required this.pieChartDisplayStateKey,
    this.middleColor,
    this.disableLarge = false,
  }) : super(key: key);
  final List<CategoryWithTotal> data;
  final double totalSpent;
  final Function(String categoryPk, TransactionCategory? category)
      setSelectedCategory;
  final GlobalKey<PieChartDisplayState>? pieChartDisplayStateKey;
  final Color? middleColor;
  final bool disableLarge;

  @override
  Widget build(BuildContext context) {
    final List<CategoryWithTotal> dataFiltered = [];
    int numberZeroTransactions = 0;
    // Remove all the categories with a total of 0
    // This fixes the touch index offset for PieChartDisplay!
    for (CategoryWithTotal categoryWithTotal in data) {
      if (categoryWithTotal.total == 0) {
        numberZeroTransactions++;
      } else {
        dataFiltered.add(categoryWithTotal);
      }
    }
    return Container(
      width: enableDoubleColumn(context) == false || disableLarge ? 200 : 300,
      height: enableDoubleColumn(context) == false || disableLarge ? 200 : 300,
      child: Stack(
        alignment: AlignmentDirectional.center,
        children: [
          ScaledAnimatedSwitcher(
            keyToWatch:
                (data.length <= 0 || numberZeroTransactions == data.length)
                    .toString(),
            child: data.length <= 0 || numberZeroTransactions == data.length
                ? Container(
                    key: ValueKey(1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context)
                          .colorScheme
                          .secondaryContainer
                          .withOpacity(0.3),
                    ),
                  )
                : PieChartDisplay(
                    data: dataFiltered,
                    totalSpent: totalSpent,
                    setSelectedCategory: setSelectedCategory,
                    key: pieChartDisplayStateKey,
                    disableLarge: disableLarge,
                  ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: enableDoubleColumn(context) == false || disableLarge
                    ? 105
                    : 130,
                height: enableDoubleColumn(context) == false || disableLarge
                    ? 105
                    : 130,
                decoration: BoxDecoration(
                  color: middleColor?.withOpacity(0.2) ??
                      getColor(context, "white").withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: enableDoubleColumn(context) == false || disableLarge
                    ? 80
                    : 110,
                height: enableDoubleColumn(context) == false || disableLarge
                    ? 80
                    : 110,
                decoration: BoxDecoration(
                    color:
                        middleColor ?? Theme.of(context).colorScheme.background,
                    shape: BoxShape.circle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

GlobalKey<PieChartDisplayState> pieChartDisplayStatePastBudgetKey = GlobalKey();

class PieChartDisplay extends StatefulWidget {
  PieChartDisplay({
    Key? key,
    required this.data,
    required this.totalSpent,
    required this.setSelectedCategory,
    this.disableLarge = false,
  }) : super(key: key);
  final List<CategoryWithTotal> data;
  final double totalSpent;
  final Function(String categoryPk, TransactionCategory? category)
      setSelectedCategory;
  final bool disableLarge;
  @override
  State<StatefulWidget> createState() => PieChartDisplayState();
}

class _PieChartDataCacheKey {
  const _PieChartDataCacheKey({
    required this.dataSignature,
    required this.totalSpent,
    required this.touchedIndex,
    required this.theme,
    required this.localeTag,
    required this.reduceMotion,
    required this.doubleColumn,
    required this.disableLarge,
    required this.settingsSignature,
  });

  final String dataSignature;
  final double totalSpent;
  final int touchedIndex;
  final ThemeData theme;
  final String localeTag;
  final bool reduceMotion;
  final bool doubleColumn;
  final bool disableLarge;
  final String settingsSignature;

  @override
  bool operator ==(Object other) {
    return other is _PieChartDataCacheKey &&
        dataSignature == other.dataSignature &&
        totalSpent == other.totalSpent &&
        touchedIndex == other.touchedIndex &&
        theme == other.theme &&
        localeTag == other.localeTag &&
        reduceMotion == other.reduceMotion &&
        doubleColumn == other.doubleColumn &&
        disableLarge == other.disableLarge &&
        settingsSignature == other.settingsSignature;
  }

  @override
  int get hashCode => Object.hash(
        dataSignature,
        totalSpent,
        touchedIndex,
        theme,
        localeTag,
        reduceMotion,
        doubleColumn,
        disableLarge,
        settingsSignature,
      );
}

class PieChartDisplayState extends State<PieChartDisplay> {
  int touchedIndex = -1;
  _PieChartDataCacheKey? _pieChartDataCacheKey;
  PieChartData? _cachedPieChartData;

  @override
  void didUpdateWidget(covariant PieChartDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (touchedIndex < 0 || touchedIndex >= oldWidget.data.length) return;
    final selected = oldWidget.data[touchedIndex].category.categoryPk;
    touchedIndex =
        widget.data.indexWhere((item) => item.category.categoryPk == selected);
  }

  void setTouchedIndex(int index) {
    final int sanitizedIndex =
        index < 0 || index >= widget.data.length ? -1 : index;
    if (sanitizedIndex == touchedIndex) return;
    setState(() {
      touchedIndex = sanitizedIndex;
    });
  }

  void setTouchedCategoryPk(String? categoryPk) {
    if (categoryPk == null) return;
    final int index = widget.data
        .indexWhere((category) => category.category.categoryPk == categoryPk);
    setTouchedIndex(index);
  }

  void _handleTouch(FlTouchEvent event, PieTouchResponse? pieTouchResponse) {
    if (!event.isInterestedForInteractions) return;

    final int? rawIndex = pieTouchResponse?.touchedSection?.touchedSectionIndex;
    final int index =
        rawIndex != null && rawIndex >= 0 && rawIndex < widget.data.length
            ? rawIndex
            : -1;
    if (index < 0) return;

    if (event is! FlTapDownEvent && event is! FlLongPressMoveUpdate) return;
    if (touchedIndex == index) {
      if (event is FlTapDownEvent) {
        setTouchedIndex(-1);
        widget.setSelectedCategory("-1", null);
      }
      return;
    }
    setTouchedIndex(index);
    final category = widget.data[index].category;
    widget.setSelectedCategory(category.categoryPk, category);
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = appStateSettings["batterySaver"] == true ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    final Duration transition =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 400);
    final PieChartData pieChartData = _pieChartDataFor(context);
    return Semantics(
      container: true,
      label: "pie-chart".tr(),
      excludeSemantics: true,
      child: PinWheelReveal(
        delay: Duration.zero,
        duration: transition,
        curve: Curves.easeOutCubic,
        child: RepaintBoundary(
          child: PieChart(
            pieChartData,
            swapAnimationDuration: transition,
            swapAnimationCurve:
                reduceMotion ? Curves.linear : Curves.easeOutCubic,
          ),
        ),
      ),
    );
  }

  String _dataSignature() {
    return jsonEncode([
      for (final CategoryWithTotal item in widget.data)
        [
          item.category.categoryPk,
          item.total,
          item.category.colour,
          item.category.iconName,
          item.category.emojiIconName,
        ],
    ]);
  }

  String _settingsSignature() {
    return jsonEncode([
      for (final String key in <String>[
        'batterySaver',
        'percentagePrecision',
        'customNumberFormat',
        'numberFormatDecimal',
        'numberFormatDelimiter',
        'numberFormatCurrencyFirst',
        'increaseTextContrast',
        'font',
        'locale',
        'colorTintCategoryIcon',
        'materialYou',
        'accentSystemColor',
        'accentColor',
        'theme',
      ])
        appStateSettings[key]?.toString(),
    ]);
  }

  PieChartData _pieChartDataFor(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String localeTag =
        Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? '';
    final bool reduceMotion = appStateSettings["batterySaver"] == true ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    final bool doubleColumn = enableDoubleColumn(context);
    final _PieChartDataCacheKey cacheKey = _PieChartDataCacheKey(
      dataSignature: _dataSignature(),
      totalSpent: widget.totalSpent,
      touchedIndex: touchedIndex,
      theme: theme,
      localeTag: localeTag,
      reduceMotion: reduceMotion,
      doubleColumn: doubleColumn,
      disableLarge: widget.disableLarge,
      settingsSignature: _settingsSignature(),
    );
    final PieChartData? cached = _cachedPieChartData;
    if (cached != null && cacheKey == _pieChartDataCacheKey) return cached;

    final PieChartData data = PieChartData(
      startDegreeOffset: -45,
      pieTouchData: PieTouchData(touchCallback: _handleTouch),
      borderData: FlBorderData(
        show: false,
      ),
      sectionsSpace: 0,
      centerSpaceRadius: 0,
      sections: _showingSections(context, doubleColumn),
    );
    _pieChartDataCacheKey = cacheKey;
    _cachedPieChartData = data;
    return data;
  }

  List<PieChartSectionData> showingSections() {
    return _showingSections(context, enableDoubleColumn(context));
  }

  List<PieChartSectionData> _showingSections(
      BuildContext context, bool doubleColumn) {
    double totalPercentAccumulated = 0;
    return List.generate(widget.data.length, (i) {
      final bool isTouched = i == touchedIndex;
      final double radius = doubleColumn == false || widget.disableLarge
          ? isTouched
              ? 106.0
              : 100.0
          : isTouched
              ? 146.0
              : 136.0;
      final double widgetScale = isTouched ? 1.3 : 1.0;
      bool isTouchingSameColorSection = false;
      if (nullIfIndexOutOfRange(widget.data, i - 1)?.category.colour ==
              widget.data[i].category.colour ||
          nullIfIndexOutOfRange(widget.data, i + 1)?.category.colour ==
              widget.data[i].category.colour) {
        isTouchingSameColorSection = true;
      }
      final Color color = dynamicPastel(
        context,
        HexColor(widget.data[i].category.colour,
            defaultColor: Theme.of(context).colorScheme.primary),
        amountLight: 0.3 +
            (isTouchingSameColorSection && i % 3 == 0 ? 0.2 : 0) +
            (isTouchingSameColorSection && i % 3 == 1 ? 0.35 : 0),
        amountDark: 0.1 +
            (isTouchingSameColorSection && i % 3 == 0 ? 0.2 : 0) +
            (isTouchingSameColorSection && i % 3 == 1 ? 0.35 : 0),
      );
      double percent = widget.totalSpent == 0
          ? 0
          : (widget.data[i].total / widget.totalSpent * 100).abs();
      totalPercentAccumulated = totalPercentAccumulated + percent;
      return PieChartSectionData(
        color: color,
        value: widget.totalSpent == 0
            ? 5
            : (widget.data[i].total / widget.totalSpent).abs(),
        title: "",
        radius: radius,
        badgeWidget: _Badge(
          totalPercentAccumulated: totalPercentAccumulated,
          scale: widgetScale,
          color: color,
          iconName: widget.data[i].category.iconName ?? "",
          categoryColor: HexColor(widget.data[i].category.colour,
              defaultColor: Theme.of(context).colorScheme.primary),
          emojiIconName: widget.data[i].category.emojiIconName,
          percent: percent,
          isTouched: isTouched,
        ),
        titlePositionPercentageOffset: 1.4,
        badgePositionPercentageOffset: .98,
      );
    });
  }
}

class _Badge extends StatelessWidget {
  final double scale;
  final Color color;
  final String iconName;
  final String? emojiIconName;
  final double percent;
  final bool isTouched;
  final Color categoryColor;
  final double totalPercentAccumulated;

  const _Badge({
    Key? key,
    required this.scale,
    required this.color,
    required this.iconName,
    required this.emojiIconName,
    required this.percent,
    required this.isTouched,
    required this.categoryColor,
    required this.totalPercentAccumulated,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = appStateSettings["batterySaver"] == true ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    final Duration badgeDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 400);
    bool showIcon = percent.abs() < 5;
    return AnimatedScale(
      curve: Curves.easeOutCubic,
      duration: badgeDuration,
      scale: showIcon ? (isTouched ? 1.0 : 0.0) : scale,
      child: AnimatedSwitcher(
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
        child: Container(
          key: ValueKey(iconName),
          height: 45,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color,
              width: 2.5,
            ),
          ),
          child: Stack(
            alignment: AlignmentDirectional.center,
            children: [
              AnimatedOpacity(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                opacity: this.scale == 1 ? 0 : 1,
                child: Center(
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      // Prevent overlapping labels when displayed on top
                      // Divider percent by 2, because the label is in the middle
                      // This means any label location that is past 50% will change orientation
                      totalPercentAccumulated - percent / 2 < 50 ? -34 : 34,
                    ),
                    child: IntrinsicWidth(
                      child: Container(
                        height: 20,
                        padding: EdgeInsetsDirectional.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadiusDirectional.circular(5),
                          border: Border.all(
                            color: color,
                            width: 1.5,
                          ),
                          color: Theme.of(context).colorScheme.background,
                        ),
                        child: Center(
                          child: MediaQuery(
                            child: TextFont(
                              text: convertToPercent(percent),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              textAlign: TextAlign.center,
                            ),
                            data: MediaQuery.of(context)
                                .copyWith(textScaler: TextScaler.linear(1.0)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.background,
                ),
                child: Center(
                  // child: SimpleShadow(
                  //   child: Image(
                  //     image: assetImage,
                  //     width: 23,
                  //   ),
                  //   opacity: 0.8,
                  //   color: categoryColor,
                  //   offset: Offset(0, 0),
                  //   sigma: 1,
                  // ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.light
                          ? dynamicPastel(context, categoryColor,
                              amountLight: 0.55, amountDark: 0.35)
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    padding: EdgeInsetsDirectional.all(8),
                    child: emojiIconName != null
                        ? Container()
                        : CacheCategoryIcon(
                            iconName: iconName,
                            size: 34,
                          ),
                  ),
                ),
              ),
              emojiIconName != null
                  ? EmojiIcon(
                      emojiIconName: emojiIconName,
                      size: 34 * 0.7,
                    )
                  : SizedBox.shrink(),
            ],
          ),
        ),
      ),
    );
  }
}
