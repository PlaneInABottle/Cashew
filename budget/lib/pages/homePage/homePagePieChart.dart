import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addCategoryPage.dart';
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/spendingSummaryHelper.dart';
import 'package:budget/struct/pieChartSummaryStream.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/categoryEntry.dart';
import 'package:budget/widgets/currencyConvertedStreamBuilder.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/transactionEntry/incomeAmountArrow.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/pieChart.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:expandable_page_view/expandable_page_view.dart';
import 'package:budget/widgets/pageIndicator.dart';

class HomePagePieChart extends StatefulWidget {
  const HomePagePieChart({super.key});

  @override
  State<HomePagePieChart> createState() => _HomePagePieChartState();
}

class _HomePagePieChartState extends State<HomePagePieChart>
    with SingleTickerProviderStateMixin {
  void openPieChartSettings() async {
    await openPieChartHomePageBottomSheetSettings(context);
    homePageStateKey.currentState?.refreshState();
  }

  late final _pageController = PageController(
      initialPage: appStateSettings["pieChartTotal"] != "incoming" ? 0 : 1);
  final GlobalKey<_PieChartHomeAndCategorySummaryState> _outgoingSummaryKey =
      GlobalKey();
  final GlobalKey<_PieChartHomeAndCategorySummaryState> _incomingSummaryKey =
      GlobalKey();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _clearSummarySelections() {
    _outgoingSummaryKey.currentState?.clearCategorySelection();
    _incomingSummaryKey.currentState?.clearCategorySelection();
  }

  @override
  Widget build(BuildContext context) {
    const double borderRadius = 15;
    return KeepAliveClientMixin(
      child: Padding(
        padding:
            const EdgeInsetsDirectional.only(bottom: 13, start: 13, end: 13),
        child: Container(
          decoration: BoxDecoration(
            boxShadow: boxShadowCheck(boxShadowGeneral(context)),
            borderRadius: BorderRadiusDirectional.circular(borderRadius),
          ),
          child: ClipRRect(
            borderRadius: BorderRadiusDirectional.circular(borderRadius),
            child: Tappable(
              borderRadius: borderRadius,
              onLongPress: openPieChartSettings,
              onTap: _clearSummarySelections,
              color: getColor(context, "lightDarkAccentHeavyLight"),
              child: LayoutBuilder(builder: (context, constraints) {
                if (constraints.maxWidth < 320 * 2 + 50) {
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(bottom: 25),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ExpandablePageView(
                          estimatedPageSize: 255,
                          onPageChanged: (value) {
                            updateSettings(
                              "pieChartTotal",
                              value == 0 ? "outgoing" : "incoming",
                              updateGlobalState: false,
                            );
                          },
                          animationDuration: Duration(milliseconds: 500),
                          animateFirstPage: true,
                          pageSnapping: true,
                          clipBehavior: Clip.none,
                          controller: _pageController,
                          children: [
                            PieChartHomeAndCategorySummary(
                                key: _outgoingSummaryKey, isIncome: false),
                            PieChartHomeAndCategorySummary(
                                key: _incomingSummaryKey, isIncome: true)
                          ],
                        ),
                        PositionedDirectional(
                          start: 0,
                          end: 0,
                          bottom: -10,
                          child: PageIndicator(
                            controller: _pageController,
                            itemCount: 2,
                          ),
                        ),
                        PositionedDirectional(
                          top: 0,
                          end: 0,
                          child: IncomeOutcomeArrowPageIndicator(
                            controller: _pageController,
                            onTap: (isIncome) {
                              _pageController.animateToPage(
                                isIncome ? 0 : 1,
                                duration: Duration(milliseconds: 600),
                                curve: Curves.easeInOutCubicEmphasized,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return Padding(
                  padding: EdgeInsetsDirectional.only(bottom: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: PieChartHomeAndCategorySummary(
                          key: _outgoingSummaryKey,
                          isIncome: false,
                          animatedSizeCategoryContainer: true,
                        ),
                      ),
                      Expanded(
                        child: PieChartHomeAndCategorySummary(
                          key: _incomingSummaryKey,
                          isIncome: true,
                          animatedSizeCategoryContainer: true,
                        ),
                      )
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class IncomeOutcomeArrowPageIndicator extends StatelessWidget {
  final PageController controller;
  final Function(bool isIncome) onTap;

  IncomeOutcomeArrowPageIndicator({
    required this.controller,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        int currentPage =
            controller.page?.round().toInt() ?? controller.initialPage;
        bool isIncome = currentPage != 0;
        return Tappable(
          borderRadius: 100,
          onTap: () => onTap(isIncome),
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(8.0),
            child: IncomeOutcomeArrow(
              iconSize: 30,
              width: 30,
              isIncome: isIncome,
              color: isIncome
                  ? getColor(context, "incomeAmount")
                  : getColor(context, "expenseAmount"),
            ),
          ),
        );
      },
    );
  }
}

class PieChartHomeAndCategorySummary extends StatefulWidget {
  const PieChartHomeAndCategorySummary(
      {required this.isIncome,
      this.animatedSizeCategoryContainer = false,
      this.selectedCategory,
      super.key});
  final bool isIncome;
  final bool animatedSizeCategoryContainer;
  final TransactionCategory? selectedCategory;

  @override
  State<PieChartHomeAndCategorySummary> createState() =>
      _PieChartHomeAndCategorySummaryState();
}

class _PieChartHomeAndCategorySummaryState
    extends State<PieChartHomeAndCategorySummary> {
  GlobalKey<PieChartDisplayState> pieChartDisplayStateKey = GlobalKey();
  TransactionCategory? selectedCategory;
  bool expandCategorySelection = false;
  bool showAllSubcategories = appStateSettings["showAllSubcategories"];
  FinanceDatabase? _pinnedWalletsDatabase;
  Stream<List<TransactionWallet>>? _pinnedWalletsStream;

  @override
  void initState() {
    super.initState();
    selectedCategory = widget.selectedCategory;
  }

  @override
  void didUpdateWidget(covariant oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedCategory != oldWidget.selectedCategory) {
      if (widget.selectedCategory == null) {
        clearCategorySelection();
      } else {
        setState(() {
          selectedCategory = widget.selectedCategory;
        });
      }
    }
  }

  void clearCategorySelection() {
    pieChartDisplayStateKey.currentState?.setTouchedIndex(-1);
    if (selectedCategory == null && expandCategorySelection == false) return;
    setState(() {
      selectedCategory = null;
      expandCategorySelection = false;
    });
  }

  void _selectCategory(TransactionCategory? category) {
    if (category == null) {
      clearCategorySelection();
      return;
    }
    if (expandCategorySelection &&
        selectedCategory?.categoryPk == category.categoryPk) {
      return;
    }
    setState(() {
      selectedCategory = category;
      expandCategorySelection = true;
    });
  }

  Stream<List<TransactionWallet>> _pinnedWalletsWatchStream() {
    if (_pinnedWalletsStream == null ||
        !identical(_pinnedWalletsDatabase, database)) {
      _pinnedWalletsDatabase = database;
      _pinnedWalletsStream =
          database.getAllPinnedWallets(HomePageWidgetDisplay.PieChart).$1;
    }
    return _pinnedWalletsStream!;
  }

  void openPieChartSettings() async {
    await openPieChartHomePageBottomSheetSettings(context);
    homePageStateKey.currentState?.refreshState();
  }

  void toggleAllSubcategories() {
    setState(() {
      showAllSubcategories = !showAllSubcategories;
    });
    Future.delayed(Duration(milliseconds: 10), () {
      if (expandCategorySelection)
        pieChartDisplayStateKey.currentState
            ?.setTouchedCategoryPk(selectedCategory?.categoryPk);
    });

    updateSettings("showAllSubcategories", showAllSubcategories,
        updateGlobalState: false);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransactionWallet>>(
      stream: _pinnedWalletsWatchStream(),
      builder: (context, snapshot) {
        if (snapshot.hasData ||
            appStateSettings["pieChartAllWallets"] == true) {
          List<String>? walletPks =
              (snapshot.data ?? []).map((item) => item.walletPk).toList();
          if (walletPks.length <= 0 ||
              appStateSettings["pieChartAllWallets"] == true) walletPks = null;
          return ValueListenableBuilder<int>(
            valueListenable: currencySettingsVersion,
            builder: (context, _, __) {
              final AllWallets allWallets =
                  Provider.of<AllWallets>(context, listen: true);
              final SearchFilters searchFilters = SearchFilters(expenseIncome: [
                if (appStateSettings["pieChartIncomeAndExpenseOnly"] == true)
                  (widget.isIncome == true
                      ? ExpenseIncome.income
                      : ExpenseIncome.expense)
              ]);
              final PieChartSummaryStreamKey key =
                  PieChartSummaryStreamKey.build(
                allWallets: allWallets,
                walletPks: walletPks,
                isIncome: widget.isIncome,
                followCustomPeriodCycle: true,
                cycleSettingsExtension: "PieChart",
                forcedDateTimeRange: null,
                searchFilters: searchFilters,
              );
              return CurrencyConvertedStreamBuilder<List<CategoryWithTotal>>(
                snapshot: key.conversionSnapshot,
                streamKey: key,
                streamFactory: (_) => key.createStream(),
                builder: (context, data, dataSnapshot, hasData) {
                  if (!hasData || data == null) {
                    return SizedBox(height: 255);
                  }
                TotalSpentCategoriesSummary s =
                    watchTotalSpentInTimeRangeHelper(
                  dataInput: data,
                  showAllSubcategories: showAllSubcategories,
                  multiplyTotalBy: 1,
                  absoluteTotal: true,
                );

                List<Widget> categoryEntries = [];
                double totalSpentPercent = 45 / 360;
                data.asMap().forEach(
                  (index, category) {
                    if (selectedCategory?.categoryPk ==
                            category.category.categoryPk ||
                        selectedCategory?.mainCategoryPk ==
                            category.category.categoryPk)
                      categoryEntries.add(
                        CategoryEntry(
                          conversionSnapshot: dataSnapshot,
                          percentageOffset: totalSpentPercent,
                          getPercentageAfterText: (double categorySpent) {
                            return "of-total".tr().toLowerCase();
                          },
                          useHorizontalPaddingConstrained: false,
                          expandSubcategories: showAllSubcategories ||
                              category.category.categoryPk ==
                                  selectedCategory?.categoryPk ||
                              category.category.categoryPk ==
                                  selectedCategory?.mainCategoryPk,
                          subcategoriesWithTotalMap:
                              s.subCategorySpendingIndexedByMainCategoryPk,
                          todayPercent: 0,
                          overSpentColor: category.total > 0
                              ? getColor(context, "incomeAmount")
                              : getColor(context, "expenseAmount"),
                          showIncomeExpenseIcons: true,
                          onLongPress: (TransactionCategory category,
                              CategoryBudgetLimit? categoryBudgetLimit) {
                            pushRoute(
                              context,
                              AddCategoryPage(
                                routesToPopAfterDelete:
                                    RoutesToPopAfterDelete.One,
                                category: category,
                              ),
                            );
                          },
                          categoryBudgetLimit: category.categoryBudgetLimit,
                          category: category.category,
                          totalSpent: s.totalSpent,
                          transactionCount: category.transactionCount,
                          categorySpent: category.total,
                          onTap: (TransactionCategory tappedCategory, _) {
                            pushRoute(
                              context,
                              TransactionsSearchPage(
                                initialFilters: SearchFilters().copyWith(
                                  dateTimeRange:
                                      getDateTimeRangeForPassedSearchFilters(
                                          cycleSettingsExtension: "PieChart"),
                                  categoryPks: selectedCategory
                                              ?.mainCategoryPk !=
                                          null
                                      ? [selectedCategory!.mainCategoryPk ?? ""]
                                      : selectedCategory == null
                                          ? null
                                          : [selectedCategory!.categoryPk],
                                  subcategoryPks: selectedCategory != null &&
                                          selectedCategory?.mainCategoryPk !=
                                              null
                                      ? [selectedCategory!.categoryPk]
                                      : null,
                                  positiveCashFlow: appStateSettings[
                                              "pieChartIncomeAndExpenseOnly"] ==
                                          true
                                      ? null
                                      : widget.isIncome,
                                  expenseIncome: [
                                    if (appStateSettings[
                                            "pieChartIncomeAndExpenseOnly"] ==
                                        true)
                                      (widget.isIncome == true
                                          ? ExpenseIncome.income
                                          : ExpenseIncome.expense)
                                  ],
                                ),
                              ),
                            );
                          },
                          selected: false,
                          allSelected: true,
                        ),
                      );
                    if (s.totalSpent != 0)
                      totalSpentPercent += category.total.abs() / s.totalSpent;
                  },
                );

                return Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                              start: 10, end: 10, bottom: 15, top: 30),
                          child: LayoutBuilder(
                            builder: (_, boxConstraints) {
                              bool showTopCategoriesLegend =
                                  boxConstraints.maxWidth > 320 &&
                                      data.length > 0;
                              return Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showTopCategoriesLegend)
                                    Flexible(
                                      flex: 1,
                                      child: Padding(
                                        padding: EdgeInsetsDirectional.only(
                                            start: 12),
                                        child: TopCategoriesSpentLegend(
                                          categoriesWithTotal: data
                                              .take(
                                                boxConstraints.maxWidth < 420
                                                    ? 3
                                                    : 5,
                                              )
                                              .toList(),
                                        ),
                                      ),
                                    ),
                                  Flexible(
                                    flex: 2,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: AlignmentDirectional.center,
                                      children: [
                                        Padding(
                                          padding: EdgeInsetsDirectional.only(
                                              end: showTopCategoriesLegend
                                                  ? 20
                                                  : 0),
                                          child: PieChartWrapper(
                                            disableLarge: true,
                                            pieChartDisplayStateKey:
                                                pieChartDisplayStateKey,
                                            data: s
                                                .dataFilterUnassignedTransactions,
                                            totalSpent: s.totalSpent,
                                            setSelectedCategory:
                                                (categoryPk, category) {
                                              _selectCategory(category);
                                            },
                                            middleColor: getColor(context,
                                                "lightDarkAccentHeavyLight"),
                                          ),
                                        ),
                                        if (data.length <= 0)
                                          Padding(
                                            padding:
                                                const EdgeInsetsDirectional.all(
                                                    8.0),
                                            child: Column(
                                              children: [
                                                ConstrainedBox(
                                                  constraints: BoxConstraints(
                                                      maxWidth: boxConstraints
                                                                      .maxWidth -
                                                                  50 <=
                                                              10
                                                          ? 10
                                                          : boxConstraints
                                                                  .maxWidth -
                                                              50),
                                                  child: TextFont(
                                                    text: widget.isIncome
                                                        ? appStateSettings[
                                                                    "pieChartIncomeAndExpenseOnly"] ==
                                                                true
                                                            ? "no-income-within-period"
                                                                .tr()
                                                            : "no-incoming-within-period"
                                                                .tr()
                                                        : appStateSettings[
                                                                    "pieChartIncomeAndExpenseOnly"] ==
                                                                true
                                                            ? "no-expense-within-period"
                                                                .tr()
                                                            : "no-outgoing-within-period"
                                                                .tr(),
                                                    textAlign: TextAlign.center,
                                                    maxLines: 20,
                                                    fontSize: 17,
                                                  ),
                                                ),
                                                SizedBox(height: 15),
                                                LowKeyButton(
                                                  onTap: openPieChartSettings,
                                                  text: "select-period"
                                                      .tr()
                                                      .capitalizeFirstofEach,
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        PositionedDirectional(
                          bottom: -2,
                          start: 0,
                          end: 0,
                          child: PieChartOptions(
                            isIncomeBudget: false,
                            hasSubCategories: s.hasSubCategories,
                            selectedCategory: expandCategorySelection
                                ? selectedCategory
                                : null,
                            onClearSelection: clearCategorySelection,
                            onEditSpendingGoals: null,
                            showAllSubcategories: true,
                            toggleAllSubCategories: toggleAllSubcategories,
                            useHorizontalPaddingConstrained: false,
                          ),
                        ),
                      ],
                    ),
                    widget.animatedSizeCategoryContainer
                        ? AnimatedSizeSwitcher(
                            child: expandCategorySelection == false
                                ? Container(key: ValueKey(1), height: 10)
                                : Column(
                                    children: categoryEntries,
                                    key: ValueKey(
                                        selectedCategory?.categoryPk ?? ""),
                                  ),
                          )
                        : AnimatedSwitcher(
                            duration: Duration(milliseconds: 300),
                            child: expandCategorySelection == false
                                ? Container(key: ValueKey(1), height: 10)
                                : Column(
                                    children: categoryEntries,
                                    key: ValueKey(
                                        selectedCategory?.categoryPk ?? ""),
                                  ),
                          ),
                  ],
                );

                },
              );
            },
          );
        }
        return SizedBox(height: 255);
      },
    );
  }
}

class TopCategoriesSpentLegend extends StatelessWidget {
  const TopCategoriesSpentLegend(
      {required this.categoriesWithTotal, super.key});
  final List<CategoryWithTotal> categoriesWithTotal;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (CategoryWithTotal categoryWithTotal in categoriesWithTotal)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadiusDirectional.circular(100),
                    color: HexColor(categoryWithTotal.category.colour),
                  ),
                ),
                SizedBox(width: 5),
                Flexible(
                  child: TextFont(
                    text: categoryWithTotal.category.name,
                    fontSize: 15,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
