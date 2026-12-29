import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addBudgetPage.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/pages/creditDebtTransactionsPage.dart';
import 'package:budget/pages/homePage/homePageLineGraph.dart';
import 'package:budget/pages/homePage/homePageNetWorth.dart';
import 'package:budget/pages/pastBudgetsPage.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/spendingSummaryHelper.dart';
import 'package:budget/struct/pieChartSummaryStream.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/budgetHistoryLineGraph.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/countNumber.dart';
import 'package:budget/widgets/currencyConvertedStreamBuilder.dart';
import 'package:budget/widgets/dropdownSelect.dart';
import 'package:budget/widgets/editRowEntry.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/iconButtonScaled.dart';
import 'package:budget/widgets/incomeExpenseTabSelector.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/periodCyclePicker.dart';
import 'package:budget/widgets/scrollbarWrap.dart';
import 'package:budget/widgets/selectedTransactionsAppBar.dart';
import 'package:budget/widgets/categoryEntry.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/pieChart.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntries.dart';
import 'package:budget/widgets/transactionEntry/incomeAmountArrow.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:budget/widgets/transactionsAmountBox.dart';
import 'package:budget/widgets/util/sliverPinnedOverlapInjector.dart';
import 'package:budget/widgets/util/widgetSize.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:budget/colors.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:provider/provider.dart';
import 'package:budget/widgets/fab.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:async/async.dart' show StreamZip;
import 'package:sliver_tools/sliver_tools.dart';
import 'package:budget/widgets/util/fullPageDoubleColumnLayout.dart';
import 'package:budget/widgets/util/contextMenu.dart';

// Also known as the all spending page

DateTimeRange? createSafeDateTimeRange({DateTime? start, DateTime? end}) {
  if (start == null || end == null) {
    return null;
  } else if (start.isAfter(end)) {
    return DateTimeRange(start: end, end: start);
  } else if (start.isBefore(end)) {
    return DateTimeRange(start: start, end: end);
  } else if (start.isAtSameMomentAs(end) || start == end) {
    return DateTimeRange(start: start, end: start);
  }
  return null;
}

DateTimeRange? getDateTimeRangeForPassedSearchFilters(
    {required String cycleSettingsExtension,
    DateTimeRange? selectedDateTimeRange}) {
  if (selectedDateTimeRange != null) return selectedDateTimeRange;
  if (getStartDateOfSelectedCustomPeriod(cycleSettingsExtension) == null)
    return null;
  return createSafeDateTimeRange(
    start: getStartDateOfSelectedCustomPeriod(cycleSettingsExtension) ??
        DateTime.now().justDay(),
    end: getEndDateOfSelectedCustomPeriod(cycleSettingsExtension) ??
        DateTime.now().justDay(yearOffset: 100),
  );
}

class WatchedWalletDetailsPage extends StatelessWidget {
  const WatchedWalletDetailsPage({required this.walletPk, super.key});
  final String walletPk;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TransactionWallet>(
      stream: database.getWallet(walletPk),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          Color? accentColor = HexColor(snapshot.data?.colour);
          return CustomColorTheme(
            accentColor: snapshot.data?.colour == null ? null : accentColor,
            child: WalletDetailsPage(
              wallet: snapshot.data,
            ),
          );
        }
        return SizedBox.shrink();
      },
    );
  }
}

bool categoryIsSelectedOnAllSpending = false;

class WalletDetailsPage extends StatefulWidget {
  final TransactionWallet? wallet;
  final SearchFilters? initialSearchFilters;
  const WalletDetailsPage(
      {required this.wallet, this.initialSearchFilters, Key? key})
      : super(key: key);

  @override
  State<WalletDetailsPage> createState() => WalletDetailsPageState();
}

class WalletDetailsPageState extends State<WalletDetailsPage>
    with SingleTickerProviderStateMixin {
  late String listID = widget.wallet == null
      ? "All Spending Summary"
      : widget.wallet!.walletPk.toString() + " Wallet Summary";
  GlobalKey<PageFrameworkState> pageState = GlobalKey();
  SearchFilters? searchFilters;
  late ScrollController _scrollController = ScrollController();
  late TabController _tabController = TabController(
    length: widget.wallet == null ? 2 : 1,
    vsync: this,
    initialIndex: widget.wallet == null
        ? (appStateSettings["allSpendingLastPage"] == 1 ? 1 : 0)
        : 0,
  );

  DateTimeRange? selectedDateTimeRange;
  int? selectedDateTimeRangeIndex;

  bool appStateSettingsNetAllSpendingTotal =
      appStateSettings["netAllSpendingTotal"] == true;

  void scrollToTop() {
    pageState.currentState?.scrollToTop();
  }

  @override
  void initState() {
    _tabController.addListener(onTabController);
    searchFilters = SearchFilters();
    if (widget.initialSearchFilters != null) {
      searchFilters = widget.initialSearchFilters;
      selectedDateTimeRange = widget.initialSearchFilters?.dateTimeRange;
    } else if (widget.wallet == null) {
      allSpendingHistoryDismissedPremium = false;
      searchFilters?.loadFilterString(
        appStateSettings["allSpendingSetFiltersString"],
        skipDateTimeRange: true,
        skipSearchQuery: true,
      );
    }
    super.initState();
  }

  void onTabController() {
    updateSettings(
      "allSpendingLastPage",
      _tabController.index == 1 ? 1 : 0,
      updateGlobalState: false,
    );
  }

  @override
  void dispose() {
    _tabController.removeListener(onTabController);
    _tabController.dispose();
    // PageFramework takes care of the dispose lifecycle
    // _scrollController.dispose();
    super.dispose();
  }

  void selectAllSpendingPeriod({bool onlyShowCycleOption = false}) async {
    await openBottomSheet(
      context,
      PopupFramework(
        title: "select-period".tr(),
        child: WalletPickerPeriodCycle(
          allWalletsSettingKey: null,
          cycleSettingsExtension: "",
          homePageWidgetDisplay: null,
          onlyShowCycleOption: onlyShowCycleOption,
        ),
      ),
    );
    setState(() {
      selectedDateTimeRange = null;
    });
    homePageStateKey.currentState?.refreshState();
  }

  void selectAllSpendingFilters() async {
    if (widget.wallet == null && searchFilters != null) {
      await openBottomSheet(
        context,
        PopupFramework(
          title: "filters".tr(),
          hasPadding: false,
          child: TransactionFiltersSelection(
            setSearchFilters: setSearchFilters,
            searchFilters: searchFilters!,
            clearSearchFilters: clearSearchFilters,
          ),
        ),
      );
      Future.delayed(Duration(milliseconds: 250), () {
        updateSettings(
          "allSpendingSetFiltersString",
          searchFilters?.getFilterString(),
          updateGlobalState: false,
        );
        setState(() {});
      });
      setState(() {});
      homePageStateKey.currentState?.refreshState();
    }
  }

  void clearSearchFilters() {
    searchFilters?.clearSearchFilters();
    updateSettings("allSpendingSetFiltersString", null,
        updateGlobalState: false);
    setState(() {});
  }

  void setSearchFilters(SearchFilters searchFilters) {
    this.searchFilters = searchFilters;
  }

  void changeSelectedDateRange(int delta) {
    int index = (selectedDateTimeRangeIndex ?? 0) - delta;
    if (selectedDateTimeRangeIndex != null && index >= 0) {
      setState(() {
        selectedDateTimeRangeIndex = index;
        selectedDateTimeRange = getCycleDateTimeRange(
          "",
          currentDate: getDatePastToDetermineBudgetDate(
            index,
            getCustomCycleTempBudget(""),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Make the information displayed follow the date range of search filters
    // Force set date time range in case its set back to null we want to override its original value
    searchFilters = searchFilters?.copyWith(
      dateTimeRange: getDateTimeRangeForPassedSearchFilters(
          cycleSettingsExtension: "",
          selectedDateTimeRange: selectedDateTimeRange),
      forceSetDateTimeRange: true,
    );

    List<String>? walletPks =
        widget.wallet == null ? null : [widget.wallet?.walletPk ?? ""];

    String summaryKey(
      String tag, {
      bool? isIncome,
      String? filtersKey,
      String? extra,
    }) {
      final DateTimeRange? range = selectedDateTimeRange;
      return [
        tag,
        identityHashCode(database),
        widget.wallet?.walletPk ?? '*',
        walletPks?.join(',') ?? '*',
        filtersKey ?? '-',
        range == null
            ? '-'
            : '${range.start.millisecondsSinceEpoch}:${range.end.millisecondsSinceEpoch}',
        widget.wallet == null,
        isIncome,
        extra ?? '',
      ].join('|');
    }

    // if (widget.wallet == null &&
    //     appStateSettings["allSpendingAllWallets"] == false) {
    //   walletPks = [];
    //   for (TransactionWallet wallet in Provider.of<AllWallets>(context).list) {
    //     if ((wallet.homePageWidgetDisplay ?? [])
    //         .contains(HomePageWidgetDisplay.AllSpending)) {
    //       walletPks.add(wallet.walletPk);
    //     }
    //   }
    // }

    List<Widget> historyTabPage = [
      AllSpendingPastSpendingGraph(
        appStateSettingsNetAllSpendingTotal:
            appStateSettingsNetAllSpendingTotal,
        searchFilters: searchFilters,
        onEntryTapped: (DateTimeRange tappedRange, int tappedRangeIndex) {
          setState(() {
            // Clear selection is tapped again when full split screen
            if (enableDoubleColumn(context) &&
                tappedRange == selectedDateTimeRange) {
              selectedDateTimeRange = null;
              selectedDateTimeRangeIndex = null;
            } else {
              selectedDateTimeRange = tappedRange;
              selectedDateTimeRangeIndex = tappedRangeIndex;
            }
          });
          Future.delayed(Duration(milliseconds: 100), () {
            _tabController.animateTo(0);
          });
        },
        selectedDateTimeRange: selectedDateTimeRange,
      )
    ];

    Widget selectedTabCurrent = SelectedPeriodHeaderLabel(
      color: Theme.of(context).colorScheme.secondaryContainer,
      textColor: Theme.of(context).colorScheme.onSecondaryContainer,
      text: getLabelOfSelectedCustomPeriod("", context: context),
      onTap: () {
        selectAllSpendingPeriod();
      },
      iconData: appStateSettings["outlinedIcons"]
          ? Icons.timelapse_outlined
          : Icons.timelapse_rounded,
    );

    Widget selectedTabHistory = Builder(builder: (context) {
      String selectedRecurrenceDisplay = "";
      Budget tempBudget = getCustomCycleTempBudget("");
      selectedRecurrenceDisplay = tempBudget.periodLength.toString() +
          " " +
          recurrenceUnitLabel(
              context, tempBudget.reoccurrence, tempBudget.periodLength);
      return SelectedPeriodHeaderLabel(
        color: Theme.of(context).colorScheme.secondaryContainer,
        textColor: Theme.of(context).colorScheme.onSecondaryContainer,
        text: selectedRecurrenceDisplay,
        onTap: () {
          selectAllSpendingPeriod(onlyShowCycleOption: true);
        },
        iconData: appStateSettings["outlinedIcons"]
            ? Icons.restart_alt_outlined
            : Icons.restart_alt_rounded,
      );
    });

    String timeRangeString = "";
    if (selectedDateTimeRange != null) {
      String startDateString = getWordedDateShort(selectedDateTimeRange!.start);
      String endDateString = getWordedDateShort(selectedDateTimeRange!.end);
      timeRangeString = startDateString == endDateString
          ? startDateString
          : startDateString + " – " + endDateString;
    }

    Widget Function(VoidCallback onTap) selectedTabPeriodSelected =
        (VoidCallback onTap) => AnimatedSwitcher(
              duration: Duration(milliseconds: 500),
              child: selectedDateTimeRange == null
                  ? Container(
                      key: ValueKey(selectedDateTimeRange),
                    )
                  : SelectedPeriodHeaderLabel(
                      key: ValueKey(selectedDateTimeRange),
                      color: Theme.of(context).colorScheme.tertiaryContainer,
                      textColor:
                          Theme.of(context).colorScheme.onTertiaryContainer,
                      text: selectedDateTimeRange != null
                          ? timeRangeString
                          : getLabelOfSelectedCustomPeriod("",
                              context: context),
                      onTap: onTap,
                      iconData: appStateSettings["outlinedIcons"]
                          ? Icons.timelapse_outlined
                          : Icons.timelapse_rounded,
                    ),
            );

    Widget clearSelectedPeriodButton = AnimatedSizeSwitcher(
      child: selectedDateTimeRange == null
          ? Container(
              key: ValueKey(1),
            )
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: 7),
              child: ButtonIcon(
                key: ValueKey(2),
                tooltip: "clear".tr(),
                size: 48,
                onTap: () {
                  setState(() {
                    selectedDateTimeRange = null;
                  });
                },
                icon: appStateSettings["outlinedIcons"]
                    ? Icons.close_outlined
                    : Icons.close_rounded,
                color: Theme.of(context).colorScheme.tertiaryContainer,
                iconColor: Theme.of(context).colorScheme.onTertiaryContainer,
              ),
            ),
    );

    Widget historySettingsButtonAlwaysShow = Padding(
      padding: const EdgeInsetsDirectional.only(start: 7),
      child: ButtonIcon(
        key: ValueKey(2),
        tooltip: "settings".tr(),
        size: 48,
        onTap: () {
          openBottomSheet(
            context,
            PopupFramework(
              title: "settings".tr(),
              hasPadding: true,
              child: Column(
                children: [
                  SettingsContainerDropdown(
                    enableBorderRadius: true,
                    title: "spending-totals".tr(),
                    icon: appStateSettings["outlinedIcons"]
                        ? Icons.create_new_folder_outlined
                        : Icons.create_new_folder_rounded,
                    initial: appStateSettings["netAllSpendingTotal"].toString(),
                    items: ["false", "true"],
                    onChanged: (value) {
                      updateSettings("netAllSpendingTotal", value == "true",
                          updateGlobalState: false);
                      setState(() {
                        appStateSettingsNetAllSpendingTotal = value == "true";
                      });
                    },
                    getLabel: (item) {
                      if (item == "true") {
                        return "cumulative".tr();
                      } else if (item == "false") {
                        return "per-period".tr();
                      } else {
                        return "";
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
        icon: appStateSettings["outlinedIcons"]
            ? Icons.tune_outlined
            : Icons.tune_rounded,
      ),
    );

    Widget historySettingsButton = AnimatedBuilder(
      animation: _tabController.animation!,
      builder: (BuildContext context, Widget? child) {
        return ClipRRect(
          borderRadius: BorderRadiusDirectional.circular(
              getPlatform() == PlatformOS.isIOS ? 10 : 15),
          child: SizeTransition(
            sizeFactor: _tabController.animation!,
            axis: Axis.horizontal,
            child: FadeTransition(
              opacity: _tabController.animation!,
              child: historySettingsButtonAlwaysShow,
            ),
          ),
        );
      },
    );

    Widget selectFiltersButton = AnimatedSwitcher(
      duration: Duration(milliseconds: 500),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 7),
        child: ButtonIcon(
          key: ValueKey(
            searchFilters?.isClear(ignoreDateTimeRange: true),
          ),
          tooltip: "filters".tr(),
          size: 48,
          color: searchFilters?.isClear(ignoreDateTimeRange: true) == true
              ? null
              : Theme.of(context).colorScheme.tertiaryContainer,
          iconColor: searchFilters?.isClear(ignoreDateTimeRange: true) == true
              ? null
              : Theme.of(context).colorScheme.onTertiaryContainer,
          onTap: () {
            selectAllSpendingFilters();
          },
          icon: appStateSettings["outlinedIcons"]
              ? Icons.filter_alt_outlined
              : Icons.filter_alt_rounded,
        ),
      ),
    );

    Widget tabDateFilterSelectorHeader = Padding(
      padding: EdgeInsetsDirectional.symmetric(
          horizontal: getHorizontalPaddingConstrained(
                context,
                enabled: enableDoubleColumn(context) == false &&
                    widget.wallet == null,
              ) +
              13),
      child: IncomeExpenseTabSelector(
        hasBorderRadius: true,
        onTabChanged: (_) {},
        initialTabIsIncome: appStateSettings["allSpendingLastPage"] == 1,
        showIcons: false,
        tabController: _tabController,
        expenseLabel: "current".tr(),
        incomeLabel: "history".tr(),
        expenseCustomIcon: Icon(
          appStateSettings["outlinedIcons"]
              ? Icons.event_note_outlined
              : Icons.event_note_rounded,
        ),
        incomeCustomIcon: Icon(
          appStateSettings["outlinedIcons"]
              ? Icons.history_outlined
              : Icons.history_rounded,
        ),
        belowWidgetBuilder: (bool selectedHistoryTab) {
          return Padding(
            padding: EdgeInsetsDirectional.only(top: 10),
            child: Row(
              children: [
                // Expanded(
                //   child: AnimatedSwitcher(
                //     duration: Duration(milliseconds: 500),
                //     child: OutlinedButtonStacked(
                //       key: ValueKey(getLabelOfSelectedCustomPeriod("")),
                //       fontSize: 18.5,
                //       borderRadius: 10,
                //       padding: EdgeInsetsDirectional.symmetric(
                //           horizontal: 10, vertical: 5),
                //       text: getLabelOfSelectedCustomPeriod(""),
                //       iconData: appStateSettings["outlinedIcons"]
                //           ? Icons.timelapse_outlined
                //           : Icons.timelapse_rounded,
                //       onTap: () {
                //         selectAllSpendingPeriod();
                //       },
                //       alignBeside: true,
                //     ),
                //   ),
                // ),
                Expanded(
                  child: AnimatedBuilder(
                    animation: _tabController.animation!,
                    builder: (BuildContext context, Widget? child) {
                      double animationProgress =
                          _tabController.animation?.value ?? 0;
                      return ClipRRect(
                        borderRadius: BorderRadiusDirectional.circular(
                            getPlatform() == PlatformOS.isIOS ? 10 : 15),
                        child: Stack(
                          alignment: AlignmentDirectional.center,
                          children: [
                            IgnorePointer(
                              ignoring: animationProgress > 0.5,
                              child: Transform.translate(
                                offset: Offset(-animationProgress * 100, 0),
                                child: Opacity(
                                  opacity: 1 - animationProgress,
                                  child: selectedTabCurrent,
                                ),
                              ),
                            ),
                            IgnorePointer(
                              ignoring: animationProgress < 0.5,
                              child: Transform.translate(
                                offset:
                                    Offset((1 - animationProgress) * 100, 0),
                                child: Opacity(
                                  opacity: animationProgress,
                                  child: selectedTabHistory,
                                ),
                              ),
                            ),
                            selectedTabPeriodSelected(() {
                              if (animationProgress > 0.5) {
                                selectAllSpendingPeriod(
                                    onlyShowCycleOption: true);
                              } else {
                                selectAllSpendingPeriod(
                                    onlyShowCycleOption: false);
                              }
                            }),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Stack(
                  alignment: AlignmentDirectional.center,
                  children: [
                    historySettingsButton,
                    clearSelectedPeriodButton,
                  ],
                ),
                selectFiltersButton,
              ],
            ),
          );
        },
      ),
    );

    Widget appliedFilterChipsWidget =
        searchFilters != null && widget.wallet == null
            ? Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: getHorizontalPaddingConstrained(
                    context,
                    enabled: enableDoubleColumn(context) == false &&
                        widget.wallet == null,
                  ),
                ),
                child: AppliedFilterChips(
                  padding: EdgeInsetsDirectional.only(top: 10),
                  searchFilters: searchFilters!,
                  openFiltersSelection: () {
                    selectAllSpendingFilters();
                  },
                  clearSearchFilters: clearSearchFilters,
                ),
              )
            : SizedBox.shrink();

    Widget totalNetContainer = Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
            horizontal: getHorizontalPaddingConstrained(
          context,
          enabled:
              enableDoubleColumn(context) == false && widget.wallet == null,
        )),
        child: TransactionsAmountBox(
          onLongPress: () {
            if (widget.wallet == null) {
              selectAllSpendingPeriod();
            }
          },
          label:
              widget.wallet != null ? "account-total".tr() : "net-total".tr(),
          getTextColor: appStateSettings["netTotalsColorful"] != true
              ? null
              : (double amount) {
                  double? roundedWalletWithTotal = (double.tryParse(
                      absoluteZero(amount)
                          .toStringAsFixed(widget.wallet?.decimals ?? 2)));
                  return appStateSettings["netTotalsColorful"] == true
                      ? (roundedWalletWithTotal == 0
                          ? getColor(context, "black")
                          : amount > 0
                              ? getColor(context, "incomeAmount")
                              : getColor(context, "expenseAmount"))
                      : getColor(context, "black");
                },
          absolute: false,
          streamKey: summaryKey(
            'total',
            filtersKey: (widget.wallet != null
                    ? SearchFilters().copyWith(walletPks: walletPks)
                    : (searchFilters ?? SearchFilters())
                        .copyWith(walletPks: walletPks))
                .toStreamKey(),
          ),
          streamFactory: (snapshot) => database.watchTotalWithCountOfWallet(
            isIncome: null,
            allWallets: snapshot.allWallets,
            cycleSettingsExtension: "",
            // When wallet type is normal, forcefully show all time for net-spending
            followCustomPeriodCycle: widget.wallet == null ? true : false,
            searchFilters: widget.wallet != null
                ? SearchFilters().copyWith(walletPks: walletPks)
                : (searchFilters ?? SearchFilters())
                    .copyWith(walletPks: walletPks),
            forcedDateTimeRange: selectedDateTimeRange,
          ),
          textColor: getColor(context, "black"),
          openPage: TransactionsSearchPage(
            initialFilters: widget.wallet != null
                ? SearchFilters().copyWith(walletPks: walletPks)
                : (searchFilters == null ? SearchFilters() : searchFilters)
                    ?.copyWith(
                    dateTimeRange: getDateTimeRangeForPassedSearchFilters(
                      cycleSettingsExtension: "",
                      selectedDateTimeRange: selectedDateTimeRange,
                    ),
                    walletPks: walletPks,
                  ),
          ),
        ),
      ),
    );

    // print(getDateTimeRangeForPassedSearchFilters(
    //     cycleSettingsExtension: "",
    //     selectedDateTimeRange: selectedDateTimeRange));

    List<Widget> currentTabPage = [
      SliverToBoxAdapter(
        child: Column(
          children: [
            SizedBox(height: 10),
            if (widget.wallet == null)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(child: totalNetContainer),
                  ],
                ),
              ),
            if (widget.wallet != null)
              Padding(
                padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 13 + getHorizontalPaddingConstrained(context)),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 13),
                      child: selectedTabCurrent,
                    ),
                    // TipBox(
                    //   padding: const EdgeInsetsDirectional.only(bottom: 13),
                    //   onTap: () {
                    //     pushRoute(
                    //       context,
                    //       WalletDetailsPage(
                    //         wallet: null,
                    //       ),
                    //     );
                    //   },
                    //   text: "view-all-spending-page-tip".tr(),
                    //   settingsString: "allSpendingPageTip",
                    // ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsetsDirectional.only(
                  bottom: 13, start: 13, end: 13),
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                    horizontal: getHorizontalPaddingConstrained(
                  context,
                  enabled: (enableDoubleColumn(context) == false &&
                          widget.wallet == null) ||
                      widget.wallet != null,
                )),
                child: Container(
                  decoration: BoxDecoration(
                    color: getColor(context, "lightDarkAccentHeavyLight"),
                    boxShadow: boxShadowCheck(boxShadowGeneral(context)),
                    borderRadius: BorderRadiusDirectional.circular(15),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadiusDirectional.circular(15),
                    child: Column(
                      mainAxisSize: MainAxisSize.max,
                      children: [
                        SizedBox(height: 10),
                        if (widget.wallet != null)
                          AmountSpentEntryRow(
                            hide: getDateTimeRangeForPassedSearchFilters(
                                    cycleSettingsExtension: "",
                                    selectedDateTimeRange:
                                        selectedDateTimeRange) ==
                                null,
                            openPage: TransactionsSearchPage(
                              initialFilters: (searchFilters == null
                                      ? SearchFilters()
                                      : searchFilters)
                                  ?.copyWith(
                                dateTimeRange:
                                    getDateTimeRangeForPassedSearchFilters(
                                        cycleSettingsExtension: "",
                                        selectedDateTimeRange:
                                            selectedDateTimeRange),
                                walletPks: walletPks,
                              ),
                            ),
                            absolute: false,
                            textColor: getColor(context, "black"),
                            label: "net-total".tr(),
                            streamKey: summaryKey(
                              'net-total',
                              isIncome: null,
                              filtersKey: (widget.wallet != null
                                      ? SearchFilters()
                                          .copyWith(walletPks: walletPks)
                                      : (searchFilters ?? SearchFilters())
                                          .copyWith(walletPks: walletPks))
                                  .toStreamKey(),
                            ),
                            streamFactory: (snapshot) =>
                                database.watchTotalWithCountOfWallet(
                              isIncome: null,
                              allWallets: snapshot.allWallets,
                              cycleSettingsExtension: "",
                              followCustomPeriodCycle: true,
                              searchFilters: widget.wallet != null
                                  ? SearchFilters()
                                      .copyWith(walletPks: walletPks)
                                  : (searchFilters ?? SearchFilters())
                                      .copyWith(walletPks: walletPks),
                              forcedDateTimeRange: selectedDateTimeRange,
                            ),
                          ),
                        AmountSpentEntryRow(
                          forceShow: true,
                          openPage: TransactionsSearchPage(
                            initialFilters: (searchFilters == null
                                    ? SearchFilters()
                                    : searchFilters)
                                ?.copyWith(
                              dateTimeRange:
                                  getDateTimeRangeForPassedSearchFilters(
                                      cycleSettingsExtension: "",
                                      selectedDateTimeRange:
                                          selectedDateTimeRange),
                              walletPks: walletPks,
                              expenseIncome: [ExpenseIncome.expense],
                            ),
                          ),
                          textColor: getColor(context, "expenseAmount"),
                          label: "expense".tr(),
                          streamKey: summaryKey(
                            'expense',
                            isIncome: false,
                            filtersKey: (searchFilters ?? SearchFilters())
                                .copyWith(walletPks: walletPks)
                                .toStreamKey(),
                          ),
                          streamFactory: (snapshot) =>
                              database.watchTotalWithCountOfWallet(
                            isIncome: false,
                            allWallets: snapshot.allWallets,
                            followCustomPeriodCycle: widget.wallet == null,
                            cycleSettingsExtension: "",
                            searchFilters: (searchFilters ?? SearchFilters())
                                .copyWith(walletPks: walletPks),
                            forcedDateTimeRange: selectedDateTimeRange,
                            onlyIncomeAndExpense: true,
                          ),
                        ),
                        AmountSpentEntryRow(
                          forceShow: true,
                          openPage: TransactionsSearchPage(
                            initialFilters: (searchFilters == null
                                    ? SearchFilters()
                                    : searchFilters)
                                ?.copyWith(
                              dateTimeRange:
                                  getDateTimeRangeForPassedSearchFilters(
                                      cycleSettingsExtension: "",
                                      selectedDateTimeRange:
                                          selectedDateTimeRange),
                              walletPks: walletPks,
                              expenseIncome: [ExpenseIncome.income],
                            ),
                          ),
                          textColor: getColor(context, "incomeAmount"),
                          label: "income".tr(),
                          streamKey: summaryKey(
                            'income',
                            isIncome: true,
                            filtersKey: (searchFilters ?? SearchFilters())
                                .copyWith(walletPks: walletPks)
                                .toStreamKey(),
                          ),
                          streamFactory: (snapshot) =>
                              database.watchTotalWithCountOfWallet(
                            isIncome: true,
                            allWallets: snapshot.allWallets,
                            followCustomPeriodCycle: widget.wallet == null,
                            cycleSettingsExtension: "",
                            searchFilters: (searchFilters ?? SearchFilters())
                                .copyWith(walletPks: walletPks),
                            forcedDateTimeRange: selectedDateTimeRange,
                            onlyIncomeAndExpense: true,
                          ),
                        ),
                        StreamBuilder<TransactionCategory?>(
                            stream: database.watchBalanceCorrectionCategory(),
                            builder: (context, snapshot) {
                              TransactionCategory? category = snapshot.data;
                              SearchFilters rowFilters =
                                  (searchFilters ?? SearchFilters()).copyWith(
                                categoryPks: ["0"],
                                dateTimeRange:
                                    getDateTimeRangeForPassedSearchFilters(
                                        cycleSettingsExtension: "",
                                        selectedDateTimeRange:
                                            selectedDateTimeRange),
                                walletPks: walletPks,
                                objectiveLoanPks: [null],
                              );
                              return AmountSpentEntryRow(
                                hide: category == null,
                                openPage: TransactionsSearchPage(
                                  initialFilters: rowFilters,
                                ),
                                textColor: getColor(context, "black"),
                                label: category?.name ?? "",
                                absolute: false,
                                streamKey: summaryKey(
                                  'balance-correction',
                                  filtersKey: rowFilters.toStreamKey(),
                                  extra: category?.categoryPk,
                                ),
                                streamFactory: (snapshot) => database
                                    .watchTotalCountOfTransactionsWithSearchFilters(
                                  allWallets: snapshot.allWallets,
                                  followCustomPeriodCycle:
                                      widget.wallet == null,
                                  cycleSettingsExtension: "",
                                  searchFilters: rowFilters,
                                  forcedDateTimeRange: selectedDateTimeRange,
                                ),
                              );
                            }),
                        AmountSpentEntryRow(
                          openPage: widget.wallet == null &&
                                  searchFilters?.isClear() == true &&
                                  selectedDateTimeRange == null
                              ? CreditDebtTransactions(isCredit: true)
                              : TransactionsSearchPage(
                                  initialFilters: (searchFilters == null
                                          ? SearchFilters()
                                          : searchFilters)
                                      ?.copyWith(
                                    dateTimeRange:
                                        getDateTimeRangeForPassedSearchFilters(
                                            cycleSettingsExtension: "",
                                            selectedDateTimeRange:
                                                selectedDateTimeRange),
                                    walletPks: walletPks,
                                    transactionTypes: [
                                      TransactionSpecialType.credit
                                    ],
                                  ),
                                ),
                          textColor: getColor(context, "unPaidUpcoming"),
                          label: "lent".tr(),
                          absolute: false,
                          invertSign: true,
                          streamKey: summaryKey(
                            'lent',
                            filtersKey: (searchFilters ?? SearchFilters())
                                .copyWith(walletPks: walletPks)
                                .toStreamKey(),
                          ),
                          streamFactory: (snapshot) =>
                              combineTotalWithCountStreams(
                            primary:
                                database.watchTotalWithCountOfCreditDebt(
                              isCredit: true,
                              allWallets: snapshot.allWallets,
                              followCustomPeriodCycle: widget.wallet == null,
                              cycleSettingsExtension: "",
                              searchFilters: (searchFilters ?? SearchFilters())
                                  .copyWith(walletPks: walletPks),
                              forcedDateTimeRange: selectedDateTimeRange,
                              selectedTab: null,
                            ),
                            secondary: database
                                .watchTotalWithCountOfCreditDebtLongTermLoansOffset(
                              isCredit: true,
                              allWallets: snapshot.allWallets,
                              followCustomPeriodCycle: widget.wallet == null,
                              cycleSettingsExtension: "",
                              searchFilters: (searchFilters ?? SearchFilters())
                                  .copyWith(walletPks: walletPks),
                              forcedDateTimeRange: selectedDateTimeRange,
                              selectedTab: null,
                            ),
                          ),
                        ),
                        AmountSpentEntryRow(
                          openPage: widget.wallet == null &&
                                  searchFilters?.isClear() == true &&
                                  selectedDateTimeRange == null
                              ? CreditDebtTransactions(isCredit: false)
                              : TransactionsSearchPage(
                                  initialFilters: (searchFilters == null
                                          ? SearchFilters()
                                          : searchFilters)
                                      ?.copyWith(
                                    dateTimeRange:
                                        getDateTimeRangeForPassedSearchFilters(
                                            cycleSettingsExtension: "",
                                            selectedDateTimeRange:
                                                selectedDateTimeRange),
                                    walletPks: walletPks,
                                    transactionTypes: [
                                      TransactionSpecialType.debt
                                    ],
                                  ),
                                ),
                          textColor: getColor(context, "unPaidOverdue"),
                          label: "borrowed".tr(),
                          absolute: false,
                          invertSign: false,
                          streamKey: summaryKey(
                            'borrowed',
                            filtersKey: (searchFilters ?? SearchFilters())
                                .copyWith(walletPks: walletPks)
                                .toStreamKey(),
                          ),
                          streamFactory: (snapshot) =>
                              combineTotalWithCountStreams(
                            primary:
                                database.watchTotalWithCountOfCreditDebt(
                              isCredit: false,
                              allWallets: snapshot.allWallets,
                              followCustomPeriodCycle: widget.wallet == null,
                              cycleSettingsExtension: "",
                              searchFilters: (searchFilters ?? SearchFilters())
                                  .copyWith(walletPks: walletPks),
                              forcedDateTimeRange: selectedDateTimeRange,
                              selectedTab: null,
                            ),
                            secondary: database
                                .watchTotalWithCountOfCreditDebtLongTermLoansOffset(
                              isCredit: false,
                              allWallets: snapshot.allWallets,
                              followCustomPeriodCycle: widget.wallet == null,
                              cycleSettingsExtension: "",
                              searchFilters: (searchFilters ?? SearchFilters())
                                  .copyWith(walletPks: walletPks),
                              forcedDateTimeRange: selectedDateTimeRange,
                              selectedTab: null,
                            ),
                          ),
                        ),
                        AmountSpentEntryRow(
                          openPage: widget.wallet == null &&
                                  searchFilters?.isClear() == true &&
                                  selectedDateTimeRange == null
                              ? UpcomingOverdueTransactions(
                                  overdueTransactions: false)
                              : TransactionsSearchPage(
                                  initialFilters: (searchFilters == null
                                          ? SearchFilters()
                                          : searchFilters)
                                      ?.copyWith(
                                    dateTimeRange:
                                        getDateTimeRangeForPassedSearchFilters(
                                                  cycleSettingsExtension: "",
                                                  selectedDateTimeRange:
                                                      selectedDateTimeRange,
                                                ) ==
                                                null
                                            ? null
                                            : createSafeDateTimeRange(
                                                start: DateTime.now(),
                                                end:
                                                    getDateTimeRangeForPassedSearchFilters(
                                                  cycleSettingsExtension: "",
                                                  selectedDateTimeRange:
                                                      selectedDateTimeRange,
                                                )?.end,
                                              ),
                                    walletPks: walletPks,
                                    transactionTypes: [
                                      TransactionSpecialType.upcoming,
                                      TransactionSpecialType.repetitive,
                                      TransactionSpecialType.subscription,
                                    ],
                                    paidStatus: [PaidStatus.notPaid],
                                  ),
                                ),
                          textColor: getColor(context, "textLight"),
                          label: "upcoming".tr(),
                          absolute: false,
                          streamKey: summaryKey(
                            'upcoming',
                            filtersKey: searchFilters
                                ?.copyWith(walletPks: walletPks)
                                .toStreamKey(),
                          ),
                          streamFactory: (snapshot) =>
                              database.watchTotalWithCountOfUpcomingOverdue(
                            isOverdueTransactions: false,
                            allWallets: snapshot.allWallets,
                            followCustomPeriodCycle: widget.wallet == null,
                            cycleSettingsExtension: "",
                            searchFilters: searchFilters?.copyWith(
                              walletPks: walletPks,
                            ),
                            forcedDateTimeRange: selectedDateTimeRange,
                          ),
                        ),
                        AmountSpentEntryRow(
                          openPage: widget.wallet == null &&
                                  searchFilters?.isClear() == true &&
                                  selectedDateTimeRange == null
                              ? UpcomingOverdueTransactions(
                                  overdueTransactions: true)
                              : TransactionsSearchPage(
                                  initialFilters: (searchFilters == null
                                          ? SearchFilters()
                                          : searchFilters)
                                      ?.copyWith(
                                    dateTimeRange:
                                        getDateTimeRangeForPassedSearchFilters(
                                                  cycleSettingsExtension: "",
                                                  selectedDateTimeRange:
                                                      selectedDateTimeRange,
                                                ) ==
                                                null
                                            ? null
                                            : createSafeDateTimeRange(
                                                start:
                                                    getDateTimeRangeForPassedSearchFilters(
                                                  cycleSettingsExtension: "",
                                                  selectedDateTimeRange:
                                                      selectedDateTimeRange,
                                                )?.start,
                                                end: DateTime.now(),
                                              ),
                                    walletPks: walletPks,
                                    transactionTypes: [
                                      TransactionSpecialType.upcoming,
                                      TransactionSpecialType.repetitive,
                                      TransactionSpecialType.subscription,
                                    ],
                                    paidStatus: [PaidStatus.notPaid],
                                  ),
                                ),
                          textColor: getColor(context, "textLight"),
                          label: "overdue".tr(),
                          absolute: false,
                          streamKey: summaryKey(
                            'overdue',
                            filtersKey: searchFilters
                                ?.copyWith(walletPks: walletPks)
                                .toStreamKey(),
                          ),
                          streamFactory: (snapshot) =>
                              database.watchTotalWithCountOfUpcomingOverdue(
                            isOverdueTransactions: true,
                            allWallets: snapshot.allWallets,
                            followCustomPeriodCycle: widget.wallet == null,
                            cycleSettingsExtension: "",
                            searchFilters: searchFilters?.copyWith(
                              walletPks: walletPks,
                            ),
                            forcedDateTimeRange: selectedDateTimeRange,
                          ),
                        ),
                        SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Padding(
            //   padding: const EdgeInsetsDirectional.only(bottom: 13, start: 13, end: 13),
            //   child: Padding(
            //     padding: EdgeInsetsDirectional.symmetric(
            //       horizontal: getHorizontalPaddingConstrained(context),
            //     ),
            //     child: Row(
            //       crossAxisAlignment: CrossAxisAlignment.center,
            //       mainAxisAlignment: MainAxisAlignment.center,
            //       children: [
            //         Expanded(
            //           child: TransactionsAmountBox(
            //             onLongPress: () {
            //               selectAllSpendingPeriod();
            //             },
            //             label: "expense".tr(),
            //             textColor: getColor(context, "expenseAmount"),
            //             totalWithCountStream:
            //                 database.watchTotalWithCountOfWallet(
            //               isIncome: false,
            //               allWallets: Provider.of<AllWallets>(context),
            //               followCustomPeriodCycle: widget.wallet == null,
            //               cycleSettingsExtension: "",
            //               searchFilters: (searchFilters ?? SearchFilters())
            //                   .copyWith(walletPks: walletPks),
            //               forcedDateTimeRange: selectedDateTimeRange,
            //               onlyIncomeAndExpense: true,
            //             ),
            //             openPage: TransactionsSearchPage(
            //               initialFilters: (searchFilters == null
            //                       ? SearchFilters()
            //                       : searchFilters)
            //                   ?.copyWith(
            //                 dateTimeRange:
            //                     getDateTimeRangeForPassedSearchFilters(
            //                         cycleSettingsExtension: "",
            //                         selectedDateTimeRange:
            //                             selectedDateTimeRange),
            //                 walletPks: walletPks,
            //                 expenseIncome: [ExpenseIncome.expense],
            //               ),
            //             ),
            //           ),
            //         ),
            //         SizedBox(width: 13),
            //         Expanded(
            //           child: TransactionsAmountBox(
            //             onLongPress: () {
            //               selectAllSpendingPeriod();
            //             },
            //             label: "income".tr(),
            //             textColor: getColor(context, "incomeAmount"),
            //             totalWithCountStream:
            //                 database.watchTotalWithCountOfWallet(
            //               isIncome: true,
            //               allWallets: Provider.of<AllWallets>(context),
            //               followCustomPeriodCycle: widget.wallet == null,
            //               cycleSettingsExtension: "",
            //               searchFilters: (searchFilters ?? SearchFilters())
            //                   .copyWith(walletPks: walletPks),
            //               forcedDateTimeRange: selectedDateTimeRange,
            //               onlyIncomeAndExpense: true,
            //             ),
            //             openPage: TransactionsSearchPage(
            //               initialFilters: (searchFilters == null
            //                       ? SearchFilters()
            //                       : searchFilters)
            //                   ?.copyWith(
            //                 dateTimeRange:
            //                     getDateTimeRangeForPassedSearchFilters(
            //                         cycleSettingsExtension: "",
            //                         selectedDateTimeRange:
            //                             selectedDateTimeRange),
            //                 walletPks: walletPks,
            //                 expenseIncome: [ExpenseIncome.income],
            //               ),
            //             ),
            //           ),
            //         ),
            //       ],
            //     ),
            //   ),
            // ),
            WalletDetailsLineGraph(
              walletPks: walletPks,
              followCustomPeriodCycle: true,
              cycleSettingsExtension: "",
              searchFilters: (searchFilters ?? SearchFilters())
                  .copyWith(walletPks: walletPks),
              selectedDateTimeRange: selectedDateTimeRange,
            ),
          ],
        ),
      ),
      WalletDetailsCategorySelection(
        walletPks: walletPks,
        searchFilters: searchFilters,
        selectedDateTimeRange: selectedDateTimeRange,
        wallet: widget.wallet,
        listID: listID,
        getDateTimeRangeForPassedSearchFilters: () =>
            getDateTimeRangeForPassedSearchFilters(
          cycleSettingsExtension: "",
          selectedDateTimeRange: selectedDateTimeRange,
        ),
      ),
      SliverToBoxAdapter(child: SizedBox(height: 40)),
    ];

    return WillPopScope(
      onWillPop: () async {
        if ((globalSelectedID.value[listID] ?? []).length > 0) {
          globalSelectedID.value[listID] = [];
          globalSelectedID.notifyListeners();
          return false;
        } else {
          return true;
        }
      },
      child: PageFramework(
        appBarBackgroundColor:
            enableDoubleColumn(context) == true && widget.wallet == null
                ? Theme.of(context).colorScheme.secondaryContainer
                : null,
        appBarBackgroundColorStart:
            enableDoubleColumn(context) == true && widget.wallet == null
                ? Theme.of(context).colorScheme.secondaryContainer
                : null,
        dragDownToDismiss: true,
        dragDownToDismissEnabled:
            enableDoubleColumn(context) && widget.wallet == null ? false : true,
        expandedHeight:
            enableDoubleColumn(context) && widget.wallet == null ? 56 : null,
        backgroundColor: Theme.of(context).colorScheme.background,
        scrollController: _scrollController,
        key: pageState,
        listID: listID,
        floatingActionButton: AnimateFABDelayed(
          fab: AddFAB(
            tooltip: "add-transaction".tr(),
            openPage: AddTransactionPage(
              routesToPopAfterDelete: RoutesToPopAfterDelete.One,
            ),
          ),
        ),
        title:
            widget.wallet == null ? "all-spending".tr() : widget.wallet!.name,
        capitalizeTitle: widget.wallet == null,
        actions: enableDoubleColumn(context) && widget.wallet == null
            ? [
                historySettingsButtonAlwaysShow,
                selectFiltersButton,
                SizedBox(width: 20),
              ]
            : [
                if (widget.wallet != null)
                  CustomPopupMenuButton(
                    showButtons: enableDoubleColumn(context),
                    keepOutFirst: true,
                    items: [
                      DropdownItemMenu(
                        id: "edit-account",
                        label: "edit-account".tr(),
                        icon: appStateSettings["outlinedIcons"]
                            ? Icons.edit_outlined
                            : Icons.edit_rounded,
                        action: () {
                          pushRoute(
                            context,
                            AddWalletPage(
                              wallet: widget.wallet,
                              routesToPopAfterDelete:
                                  RoutesToPopAfterDelete.All,
                            ),
                          );
                        },
                      ),
                      DropdownItemMenu(
                        id: "correct-total-balance",
                        label: "correct-total-balance".tr(),
                        icon: appStateSettings["outlinedIcons"]
                            ? Icons.library_add_outlined
                            : Icons.library_add_rounded,
                        action: () {
                          openBottomSheet(
                            context,
                            fullSnap: true,
                            CorrectBalancePopup(wallet: widget.wallet!),
                          );
                        },
                      ),
                      DropdownItemMenu(
                        id: "transfer-balance",
                        label: "transfer-balance".tr(),
                        icon: appStateSettings["outlinedIcons"]
                            ? Icons.compare_arrows_outlined
                            : Icons.compare_arrows_rounded,
                        action: () {
                          openBottomSheet(
                            context,
                            fullSnap: true,
                            TransferBalancePopup(
                                wallet: widget.wallet!, allowEditWallet: false),
                          );
                        },
                      ),
                    ],
                  ),
                if (widget.wallet == null)
                  AppBarIconAppear(
                    scrollController: _scrollController,
                    child: CustomPopupMenuButton(
                      showButtons: true,
                      keepOutFirst: true,
                      items: [
                        // DropdownItemMenu(
                        //   id: "select-period",
                        //   label: "select-period-tooltip".tr(),
                        //   icon: appStateSettings["outlinedIcons"]
                        //       ? Icons.timelapse_outlined
                        //       : Icons.timelapse_rounded,
                        //   action: () async {
                        //     selectAllSpendingPeriod();
                        //   },
                        // ),
                        DropdownItemMenu(
                          id: "filters",
                          label: "filters".tr(),
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.filter_alt_outlined
                              : Icons.filter_alt_rounded,
                          action: () async {
                            selectAllSpendingFilters();
                          },
                          selected: searchFilters?.isClear(
                                  ignoreDateTimeRange: true) ==
                              false,
                        ),
                      ],
                    ),
                  ),
              ],
        bodyBuilder: (scrollController, scrollPhysics, sliverAppBar) {
          if (widget.wallet == null && enableDoubleColumn(context)) {
            return FullPageDoubleColumnLayout(
              heightOfBanner: 56,
              sliverAppBar: sliverAppBar,
              leftWidget: ScrollbarWrap(
                child: CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    SliverToBoxAdapter(child: SizedBox(height: 20)),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 13),
                        child: Stack(
                          alignment: AlignmentDirectional.center,
                          children: [
                            selectedTabCurrent,
                            selectedTabPeriodSelected(
                              () {
                                selectAllSpendingPeriod(
                                    onlyShowCycleOption: false);
                              },
                            ),
                            PositionedDirectional(
                              end: 0,
                              child: clearSelectedPeriodButton,
                            )
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: appliedFilterChipsWidget,
                    ),
                    ...currentTabPage,
                  ],
                ),
              ),
              rightWidget: ScrollbarWrap(
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: SizedBox(height: 20)),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 13),
                        child: selectedTabHistory,
                      ),
                    ),
                    ...historyTabPage,
                  ],
                ),
              ),
            );
          }
          return Stack(
            children: [
              NestedScrollView(
                controller: _scrollController,
                headerSliverBuilder:
                    (BuildContext contextHeader, bool innerBoxIsScrolled) {
                  return <Widget>[
                    SliverOverlapAbsorber(
                      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                          contextHeader),
                      sliver: MultiSliver(
                        children: [
                          sliverAppBar,
                          if (widget.wallet != null)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsetsDirectional.symmetric(
                                  horizontal:
                                      getHorizontalPaddingConstrained(context),
                                ),
                                child: Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(top: 8),
                                  child: totalNetContainer,
                                ),
                              ),
                            ),
                          if (widget.wallet == null)
                            SliverToBoxAdapter(
                                child: tabDateFilterSelectorHeader),
                          if (searchFilters != null && widget.wallet == null)
                            SliverToBoxAdapter(child: appliedFilterChipsWidget),
                        ],
                      ),
                    ),
                  ];
                },
                body: Builder(
                  builder: (contextPageView) {
                    return TabBarView(
                      controller: _tabController,
                      children: [
                        ScrollbarWrap(
                          child: CustomScrollView(
                            slivers: [
                              SliverPinnedOverlapInjector(
                                handle: NestedScrollView
                                    .sliverOverlapAbsorberHandleFor(
                                        contextPageView),
                              ),
                              ...currentTabPage,
                            ],
                          ),
                        ),
                        if (widget.wallet == null)
                          ScrollbarWrap(
                            child: CustomScrollView(
                              slivers: [
                                SliverPinnedOverlapInjector(
                                  handle: NestedScrollView
                                      .sliverOverlapAbsorberHandleFor(
                                          contextPageView),
                                ),
                                ...historyTabPage,
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              // Selected period dropdown switcher
              AnimatedBuilder(
                animation: _tabController.animation!,
                builder: (BuildContext context, Widget? child) {
                  double animationProgress = _tabController.animation!.value;
                  return SelectedPeriodAppBar(
                    scrollController: _scrollController,
                    forceHide: selectedDateTimeRange == null,
                    animationProgress: animationProgress,
                    selectPeriodContent: Padding(
                      padding:
                          const EdgeInsetsDirectional.only(bottom: 3, top: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 10),
                            child: DisabledButton(
                              disabled: selectedDateTimeRangeIndex == null,
                              child: IconButtonScaled(
                                tooltip: MaterialLocalizations.of(context)
                                    .previousPageTooltip,
                                minimumTapTargetSize: 48,
                                iconData: appStateSettings["outlinedIcons"]
                                    ? Icons.chevron_left_outlined
                                    : Icons.chevron_left_rounded,
                                iconSize: 18,
                                scale: 1,
                                onTap: () {
                                  changeSelectedDateRange(-1);
                                },
                              ),
                            ),
                          ),
                          Flexible(
                            child: AnimatedSizeSwitcher(
                              child: TextFont(
                                key: ValueKey(timeRangeString),
                                text: timeRangeString,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                textAlign: TextAlign.center,
                                textColor: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                                maxLines: 2,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 10),
                            child: DisabledButton(
                              disabled: selectedDateTimeRangeIndex == null ||
                                  selectedDateTimeRangeIndex == 0,
                              child: IconButtonScaled(
                                tooltip: MaterialLocalizations.of(context)
                                    .nextPageTooltip,
                                minimumTapTargetSize: 48,
                                iconData: appStateSettings["outlinedIcons"]
                                    ? Icons.chevron_right_outlined
                                    : Icons.chevron_right_rounded,
                                iconSize: 18,
                                scale: 1,
                                onTap: () {
                                  changeSelectedDateRange(1);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
        selectedTransactionsAppBar: SelectedTransactionsAppBar(
          pageID: listID,
        ),
      ),
    );
  }
}

class DisabledButton extends StatelessWidget {
  const DisabledButton(
      {required this.child, required this.disabled, super.key});
  final Widget child;
  final bool disabled;
  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: disabled,
      child: AnimatedOpacity(
        duration: Duration(milliseconds: 200),
        opacity: disabled ? 0.3 : 1,
        child: child,
      ),
    );
  }
}

class AppBarIconAppear extends StatefulWidget {
  const AppBarIconAppear({
    required this.scrollController,
    required this.child,
    Key? key,
  }) : super(key: key);

  final ScrollController scrollController;
  final Widget child;

  @override
  _AppBarIconAppearState createState() => _AppBarIconAppearState();
}

class _AppBarIconAppearState extends State<AppBarIconAppear> {
  bool animateIn = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    bool tempAnimateIn;
    if (widget.scrollController.offset /
            widget.scrollController.position.maxScrollExtent >=
        0.99)
      tempAnimateIn = true;
    else
      tempAnimateIn = false;

    if (tempAnimateIn != animateIn) {
      setState(() {
        animateIn = tempAnimateIn;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleOpacity(
      animateIn: animateIn,
      child: widget.child,
    );
  }
}

class SelectedPeriodAppBar extends StatefulWidget {
  const SelectedPeriodAppBar({
    required this.scrollController,
    required this.forceHide,
    required this.selectPeriodContent,
    required this.animationProgress,
    Key? key,
  }) : super(key: key);

  final ScrollController scrollController;
  final bool forceHide;
  final Widget selectPeriodContent;
  final double animationProgress;

  @override
  _SelectedPeriodAppBarState createState() => _SelectedPeriodAppBarState();
}

class _SelectedPeriodAppBarState extends State<SelectedPeriodAppBar> {
  bool dropdown = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    bool tempDropdown;
    if (widget.scrollController.offset /
            widget.scrollController.position.maxScrollExtent >=
        0.99)
      tempDropdown = true;
    else
      tempDropdown = false;

    if (tempDropdown != dropdown) {
      setState(() {
        dropdown = tempDropdown;
      });
    }
  }

  Size bannerSize = Size(0, 0);

  @override
  Widget build(BuildContext context) {
    double totalTranslation = 56 + MediaQuery.of(context).padding.top;
    return Transform.translate(
      offset: Offset(0, -1),
      child: ClipRRect(
        clipper: TopSideClipper(totalTranslation),
        child: Stack(
          children: [
            AnimatedPositionedDirectional(
              curve: Curves.easeInOutCubicEmphasized,
              duration: Duration(milliseconds: 650),
              top: (dropdown &&
                      widget.animationProgress < 0.5 &&
                      widget.forceHide == false)
                  ? totalTranslation
                  : (-bannerSize.height),
              start: 0,
              end: 0,
              child: WidgetSize(
                onChange: (size) {
                  bannerSize = size;
                },
                child: Container(
                  child: widget.selectPeriodContent,
                  decoration: BoxDecoration(
                    boxShadow: boxShadowCheck(boxShadowSharp(context)),
                    color: dynamicPastel(
                      context,
                      Theme.of(context).colorScheme.secondaryContainer,
                      amountDark: 0.15,
                      amountLight: 0.3,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TopSideClipper extends CustomClipper<RRect> {
  final double customAmount;

  TopSideClipper(this.customAmount);

  @override
  RRect getClip(Size size) {
    final radius = Radius.circular(0);
    final topRect = RRect.fromRectAndRadius(
      Rect.fromPoints(Offset(0, customAmount), Offset(size.width, size.height)),
      radius,
    );
    return topRect;
  }

  @override
  bool shouldReclip(CustomClipper<RRect> oldClipper) {
    return false;
  }
}

class SizeOut extends StatefulWidget {
  const SizeOut({super.key});

  @override
  State<SizeOut> createState() => _SizeOutState();
}

class _SizeOutState extends State<SizeOut> {
  bool expanded = true;
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration.zero, () {
      setState(() {
        expanded = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: Duration(milliseconds: 700),
      curve: Curves.easeInOutCubicEmphasized,
      child: Container(
        height: expanded ? 1000 : 0,
      ),
    );
  }
}

class WalletDetailsCategorySelection extends StatefulWidget {
  const WalletDetailsCategorySelection({
    required this.walletPks,
    required this.searchFilters,
    required this.selectedDateTimeRange,
    required this.wallet,
    required this.listID,
    required this.getDateTimeRangeForPassedSearchFilters,
    super.key,
  });

  final List<String>? walletPks;
  final SearchFilters? searchFilters;
  final DateTimeRange? selectedDateTimeRange;
  final TransactionWallet? wallet;
  final String listID;
  final DateTimeRange? Function() getDateTimeRangeForPassedSearchFilters;

  @override
  State<WalletDetailsCategorySelection> createState() =>
      _WalletDetailsCategorySelectionState();
}

class _WalletDetailsCategorySelectionState
    extends State<WalletDetailsCategorySelection> {
  TransactionCategory? selectedCategory;
  bool isIncome = false;

  @override
  Widget build(BuildContext context) {
    return MultiSliver(children: [
      SliverToBoxAdapter(
        child: WalletCategoryPieChart(
          cycleSettingsExtension: "",
          selectedDateTimeRange: widget.selectedDateTimeRange,
          searchFilters: widget.searchFilters,
          isAllSpending: widget.wallet == null,
          walletPks: widget.walletPks,
          onSelectedCategory: (TransactionCategory? category) {
            // pageState.currentState?.scrollTo(500);
            setState(() {
              selectedCategory = category;
            });
            if (category == null) {
              categoryIsSelectedOnAllSpending = false;
            } else {
              categoryIsSelectedOnAllSpending = true;
            }
          },
          onSelectedIncome: (bool isIncome) {
            setState(() {
              this.isIncome = isIncome;
            });
          },
        ),
      ),
      if (selectedCategory != null)
        TransactionEntries(
          enableFutureTransactionsCollapse: false,
          // If the wallet is null, then we show use the spending time period
          widget.wallet == null
              ? getStartDateOfSelectedCustomPeriod("",
                  forcedDateTimeRange: widget.selectedDateTimeRange)
              : null,
          widget.wallet == null
              ? getEndDateOfSelectedCustomPeriod("",
                  forcedDateTimeRange: widget.selectedDateTimeRange)
              : null,
          categoryFks:
              selectedCategory != null ? [selectedCategory!.categoryPk] : [],
          walletFks: widget.walletPks ?? [],
          limit: selectedCategory == null ? 0 : 10,
          listID: widget.listID,
          showNoResults: false,
          // isIncome should be treated like outgoing/incoming
          searchFilters: widget.searchFilters?.copyWith(
            positiveCashFlow: isIncome,
          ),
          useHorizontalPaddingConstrained:
              enableDoubleColumn(context) == false && widget.wallet == null,
        ),
      // Animates the size when a category is deselected
      if (selectedCategory == null) SliverToBoxAdapter(child: SizeOut()),
      SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 8.0),
            child: ViewAllTransactionsButton(
              onPress: () {
                pushRoute(
                  context,
                  TransactionsSearchPage(
                    initialFilters: (widget.searchFilters == null
                            ? SearchFilters()
                            : widget.searchFilters)
                        ?.copyWith(
                      dateTimeRange:
                          widget.getDateTimeRangeForPassedSearchFilters(),
                      walletPks: widget.wallet == null
                          ? null
                          : [widget.wallet?.walletPk ?? ""],
                      categoryPks: selectedCategory?.mainCategoryPk != null
                          ? [selectedCategory!.mainCategoryPk ?? ""]
                          : selectedCategory == null
                              ? null
                              : [selectedCategory!.categoryPk],
                      subcategoryPks: selectedCategory != null &&
                              selectedCategory?.mainCategoryPk != null
                          ? [selectedCategory!.categoryPk]
                          : null,
                      positiveCashFlow:
                          selectedCategory == null ? null : isIncome,
                      forceSetPositiveCashFlow: true,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ]);
  }
}

class WalletCategoryPieChart extends StatefulWidget {
  const WalletCategoryPieChart({
    required this.walletPks,
    required this.onSelectedCategory,
    required this.onSelectedIncome,
    required this.cycleSettingsExtension,
    required this.isAllSpending,
    this.searchFilters,
    this.selectedDateTimeRange,
    super.key,
  });

  final List<String>? walletPks;
  final Function(TransactionCategory?) onSelectedCategory;
  final Function(bool) onSelectedIncome;
  final String cycleSettingsExtension;
  final bool isAllSpending;
  final SearchFilters? searchFilters;
  final DateTimeRange? selectedDateTimeRange;

  @override
  State<WalletCategoryPieChart> createState() => _WalletCategoryPieChartState();
}

class _WalletCategoryPieChartState extends State<WalletCategoryPieChart> {
  TransactionCategory? selectedCategory = null;
  bool isIncome = false;
  GlobalKey<PieChartDisplayState> _pieChartDisplayStateKey = GlobalKey();
  bool showAllSubcategories = appStateSettings["showAllSubcategories"];

  void _clearSelectedCategory() {
    _pieChartDisplayStateKey.currentState?.setTouchedIndex(-1);
    if (selectedCategory == null) return;
    setState(() {
      selectedCategory = null;
    });
    widget.onSelectedCategory(null);
  }

  void _selectCategory(TransactionCategory? category) {
    if (category == null) {
      _clearSelectedCategory();
      return;
    }
    if (selectedCategory?.categoryPk == category.categoryPk) return;
    setState(() {
      selectedCategory = category;
    });
    widget.onSelectedCategory(selectedCategory);
  }

  void toggleAllSubcategories() {
    setState(() {
      showAllSubcategories = !showAllSubcategories;
    });
    Future.delayed(Duration(milliseconds: 10), () {
      _pieChartDisplayStateKey.currentState
          ?.setTouchedCategoryPk(selectedCategory?.categoryPk);
    });

    updateSettings("showAllSubcategories", showAllSubcategories,
        updateGlobalState: false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsetsDirectional.symmetric(
              horizontal: getHorizontalPaddingConstrained(
            context,
            enabled: enableDoubleColumn(context) == false ||
                widget.isAllSpending == false,
          )),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
            child: IncomeExpenseTabSelector(
              hasBorderRadius: true,
              onTabChanged: (income) {
                final bool hadSelection = selectedCategory != null;
                if (income == isIncome && !hadSelection) return;
                setState(() {
                  isIncome = income;
                  selectedCategory = null;
                });
                _pieChartDisplayStateKey.currentState?.setTouchedIndex(-1);
                widget.onSelectedIncome(income);
                if (hadSelection) widget.onSelectedCategory(null);
              },
              initialTabIsIncome: false,
              incomeLabel: "incoming".tr(),
              expenseLabel: "outgoing".tr(),
            ),
          ),
        ),
        SizedBox(height: 10),
        ValueListenableBuilder<int>(
          valueListenable: currencySettingsVersion,
          builder: (context, _, __) {
            final AllWallets allWallets =
                Provider.of<AllWallets>(context, listen: true);
            final PieChartSummaryStreamKey key =
                PieChartSummaryStreamKey.build(
              allWallets: allWallets,
              walletPks: widget.walletPks,
              isIncome: isIncome,
              followCustomPeriodCycle: widget.isAllSpending,
              cycleSettingsExtension: widget.cycleSettingsExtension,
              forcedDateTimeRange: widget.selectedDateTimeRange,
              searchFilters: widget.searchFilters,
            );
            return CurrencyConvertedStreamBuilder<List<CategoryWithTotal>>(
              snapshot: key.conversionSnapshot,
              streamKey: key,
              streamFactory: (_) => key.createStream(),
              builder: (context, data, dataSnapshot, hasData) {
                if (!hasData || data == null) return SizedBox.shrink();
              TotalSpentCategoriesSummary s = watchTotalSpentInTimeRangeHelper(
                dataInput: data,
                showAllSubcategories: showAllSubcategories,
                multiplyTotalBy: -1,
              );
              List<Widget> categoryEntries = [];
              double totalSpentPercent = 45 / 360;
              data.asMap().forEach((index, category) {
                categoryEntries.add(
                  CategoryEntry(
                    conversionSnapshot: dataSnapshot,
                    percentageOffset: totalSpentPercent,
                    useHorizontalPaddingConstrained:
                        enableDoubleColumn(context) == false ||
                            widget.isAllSpending == false,
                    selectedSubCategoryPk: selectedCategory?.categoryPk,
                    expandSubcategories: showAllSubcategories ||
                        category.category.categoryPk ==
                            selectedCategory?.categoryPk ||
                        category.category.categoryPk ==
                            selectedCategory?.mainCategoryPk,
                    subcategoriesWithTotalMap:
                        s.subCategorySpendingIndexedByMainCategoryPk,
                    extraText: isIncome
                        ? "of-income".tr().toLowerCase()
                        : "of-expense".tr().toLowerCase(),
                    category: category.category,
                    totalSpent: s.totalSpent,
                    transactionCount: category.transactionCount,
                    categorySpent: category.total,
                    onTap: (TransactionCategory tappedCategory, _) {
                      if (selectedCategory?.categoryPk ==
                          tappedCategory.categoryPk) {
                        setState(() {
                          selectedCategory = null;
                        });
                        _pieChartDisplayStateKey.currentState
                            ?.setTouchedIndex(-1);
                      } else {
                        if (showAllSubcategories ||
                            tappedCategory.mainCategoryPk == null) {
                          setState(() {
                            selectedCategory = tappedCategory;
                          });
                          _pieChartDisplayStateKey.currentState
                              ?.setTouchedCategoryPk(tappedCategory.categoryPk);
                        } else {
                          // We are tapping a subcategoryEntry and it is not in the pie chart
                          // because showAllSubcategories is false and mainCategoryPk is not null
                          setState(() {
                            selectedCategory = tappedCategory;
                          });
                          _pieChartDisplayStateKey.currentState
                              ?.setTouchedCategoryPk(
                                  tappedCategory.mainCategoryPk);
                        }
                      }
                      widget.onSelectedCategory(selectedCategory);
                    },
                    selected: category.category.categoryPk ==
                            selectedCategory?.mainCategoryPk ||
                        selectedCategory?.categoryPk ==
                            category.category.categoryPk,
                    allSelected: selectedCategory == null,
                    showIncomeExpenseIcons: true,
                    getPercentageAfterText: (double categorySpent) {
                      return categorySpent > 0
                          ? "of-incoming".tr().toLowerCase()
                          : "of-outgoing".tr().toLowerCase();
                    },
                  ),
                );
                if (s.totalSpent != 0)
                  totalSpentPercent += category.total.abs() / s.totalSpent;
              });
              return Column(
                children: [
                  SizedBox(height: 30),
                  PieChartWrapper(
                    pieChartDisplayStateKey: _pieChartDisplayStateKey,
                    data: s.dataFilterUnassignedTransactions,
                    totalSpent: s.totalSpent,
                    setSelectedCategory: (categoryPk, category) {
                      _selectCategory(category);
                    },
                  ),
                  PieChartOptions(
                    isIncomeBudget: false,
                    hasSubCategories: s.hasSubCategories,
                    selectedCategory: selectedCategory,
                    onClearSelection: _clearSelectedCategory,
                    onEditSpendingGoals: null,
                    toggleAllSubCategories: toggleAllSubcategories,
                    showAllSubcategories: showAllSubcategories,
                    useHorizontalPaddingConstrained:
                        enableDoubleColumn(context) == false &&
                            widget.isAllSpending == true,
                  ),
                  ...categoryEntries,
                  SizedBox(height: 10),
                ],
              );

              },
            );
          },
        ),
      ],
    );
  }
}

class WalletDetailsLineGraph extends StatelessWidget {
  const WalletDetailsLineGraph({
    super.key,
    required this.walletPks,
    required this.followCustomPeriodCycle,
    required this.cycleSettingsExtension,
    this.searchFilters,
    this.selectedDateTimeRange,
  });
  final List<String>? walletPks;
  final bool followCustomPeriodCycle;
  final String cycleSettingsExtension;
  final SearchFilters? searchFilters;
  final DateTimeRange? selectedDateTimeRange;

  @override
  Widget build(BuildContext context) {
    DateTime? customPeriodStartDate = getStartDateOfSelectedCustomPeriod("",
        forcedDateTimeRange: selectedDateTimeRange);
    DateTime? customPeriodEndDate = getEndDateOfSelectedCustomPeriod("",
        forcedDateTimeRange: selectedDateTimeRange);
    return PastSpendingGraph(
      allTimeUpToFirstTransaction: selectedDateTimeRange == null,
      isIncome: null,
      walletPks: walletPks,
      followCustomPeriodCycle: followCustomPeriodCycle,
      cycleSettingsExtension: cycleSettingsExtension,
      forcedDateTimeRange: selectedDateTimeRange,
      // If all spending, earliestDateTime is used
      customStartDate:
          followCustomPeriodCycle == true ? customPeriodStartDate : null,
      customEndDate:
          followCustomPeriodCycle == true ? customPeriodEndDate : null,
      searchFilters: searchFilters,
      hideIfOnlyOneEntry: true,
      // extraLeftPaddingIfSmall:
      //     10, //we want this because the corner has the load more dates button
      builder: (Widget spendingGraph) {
        return Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 13),
          child: Container(
            margin: EdgeInsetsDirectional.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadiusDirectional.all(Radius.circular(15)),
              color: getColor(context, "lightDarkAccentHeavyLight"),
              boxShadow: boxShadowCheck(boxShadowGeneral(context)),
            ),
            child: spendingGraph,
          ),
        );
      },
    );
  }
}

bool allSpendingHistoryDismissedPremium = false;

class AllSpendingPastSpendingGraph extends StatefulWidget {
  const AllSpendingPastSpendingGraph({
    required this.searchFilters,
    required this.onEntryTapped,
    required this.selectedDateTimeRange,
    required this.appStateSettingsNetAllSpendingTotal,
    super.key,
  });
  final SearchFilters? searchFilters;
  final Function(DateTimeRange tappedRange, int tappedRangeIndex) onEntryTapped;
  final DateTimeRange? selectedDateTimeRange;
  final bool appStateSettingsNetAllSpendingTotal;

  @override
  State<AllSpendingPastSpendingGraph> createState() =>
      _AllSpendingPastSpendingGraphState();
}

class _SpendingGraphWalletIdentity {
  const _SpendingGraphWalletIdentity({
    required this.walletPk,
    required this.currency,
  });

  final String walletPk;
  final String? currency;

  @override
  bool operator ==(Object other) =>
      other is _SpendingGraphWalletIdentity &&
      other.walletPk == walletPk &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(walletPk, currency);
}

class _SpendingGraphCurrencyRate {
  const _SpendingGraphCurrencyRate(this.currency, this.rate);

  final String currency;
  final double rate;

  @override
  bool operator ==(Object other) =>
      other is _SpendingGraphCurrencyRate &&
      other.currency == currency &&
      _spendingGraphDoubleEquals(other.rate, rate);

  @override
  int get hashCode => Object.hash(currency, rate.hashCode);
}

bool _spendingGraphDoubleEquals(double a, double b) =>
    a == b || (a.isNaN && b.isNaN);

bool _spendingGraphValueEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is FinanceDatabase || b is FinanceDatabase) return identical(a, b);
  if (a is double && b is double) return _spendingGraphDoubleEquals(a, b);
  if (a is DateTime && b is DateTime) {
    return a.microsecondsSinceEpoch == b.microsecondsSinceEpoch;
  }
  if (a is DateTimeRange && b is DateTimeRange) {
    return a.start.microsecondsSinceEpoch == b.start.microsecondsSinceEpoch &&
        a.end.microsecondsSinceEpoch == b.end.microsecondsSinceEpoch;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_spendingGraphValueEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _spendingGraphValueHash(Object? value) {
  if (value is double && value.isNaN) return double.nan.hashCode;
  if (value is DateTime) return value.microsecondsSinceEpoch.hashCode;
  if (value is DateTimeRange) {
    return Object.hash(
      value.start.microsecondsSinceEpoch,
      value.end.microsecondsSinceEpoch,
    );
  }
  if (value is List) {
    return Object.hashAll(value.map(_spendingGraphValueHash));
  }
  return value.hashCode;
}

class _SpendingGraphStreamSnapshot {
  _SpendingGraphStreamSnapshot({
    required this.databaseRef,
    required this.hasSearchFilters,
    required this.walletPks,
    required this.categoryPks,
    required this.subcategoryPks,
    required this.budgetPks,
    required this.excludedBudgetPks,
    required this.objectivePks,
    required this.objectiveLoanPks,
    required this.expenseIncome,
    required this.positiveCashFlow,
    required this.paidStatus,
    required this.transactionTypes,
    required this.budgetTransactionFilters,
    required this.methodAdded,
    required this.amountRangeStart,
    required this.amountRangeEnd,
    required this.searchQuery,
    required this.titleContains,
    required this.noteContains,
    required this.periodRanges,
    required this.amountLoaded,
    required this.wallets,
    required this.selectedWalletPk,
    required this.selectedWalletExists,
    required this.selectedWalletCurrency,
    required this.currencyRates,
  });

  final FinanceDatabase databaseRef;
  final bool hasSearchFilters;
  final List<String>? walletPks;
  final List<String>? categoryPks;
  final List<String>? subcategoryPks;
  final List<String?>? budgetPks;
  final List<String>? excludedBudgetPks;
  final List<String?>? objectivePks;
  final List<String?>? objectiveLoanPks;
  final List<ExpenseIncome>? expenseIncome;
  final bool? positiveCashFlow;
  final List<PaidStatus>? paidStatus;
  final List<TransactionSpecialType?>? transactionTypes;
  final List<BudgetTransactionFilters>? budgetTransactionFilters;
  final List<MethodAdded?>? methodAdded;
  final double? amountRangeStart;
  final double? amountRangeEnd;
  final String? searchQuery;
  final String? titleContains;
  final String? noteContains;
  final List<DateTimeRange> periodRanges;
  final int amountLoaded;
  final List<_SpendingGraphWalletIdentity> wallets;
  final Object? selectedWalletPk;
  final bool selectedWalletExists;
  final String? selectedWalletCurrency;
  final List<_SpendingGraphCurrencyRate> currencyRates;

  List<Object?> get _values => [
        databaseRef,
        hasSearchFilters,
        walletPks,
        categoryPks,
        subcategoryPks,
        budgetPks,
        excludedBudgetPks,
        objectivePks,
        objectiveLoanPks,
        expenseIncome,
        positiveCashFlow,
        paidStatus,
        transactionTypes,
        budgetTransactionFilters,
        methodAdded,
        amountRangeStart,
        amountRangeEnd,
        searchQuery,
        titleContains,
        noteContains,
        periodRanges,
        amountLoaded,
        wallets,
        selectedWalletPk,
        selectedWalletExists,
        selectedWalletCurrency,
        currencyRates,
      ];

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _SpendingGraphStreamSnapshot) return false;
    final List<Object?> mine = _values;
    final List<Object?> theirs = other._values;
    if (mine.length != theirs.length) return false;
    for (int i = 0; i < mine.length; i++) {
      if (!_spendingGraphValueEquals(mine[i], theirs[i])) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_values.map(_spendingGraphValueHash));
}

class _SpendingGraphStreams {
  _SpendingGraphStreams({
    required this.snapshot,
    required this.dateTimeRanges,
    required this.mergedStreamsIncome,
    required this.mergedStreamsExpense,
    required this.mergedStreamsNet,
    required this.totalNetBeforeExpenseStream,
    required this.totalNetBeforeIncomeStream,
  });

  final _SpendingGraphStreamSnapshot snapshot;
  final List<DateTimeRange> dateTimeRanges;
  final Stream<List<TotalWithCount?>> mergedStreamsIncome;
  final Stream<List<TotalWithCount?>> mergedStreamsExpense;
  final Stream<List<TotalWithCount?>> mergedStreamsNet;
  final Stream<double?> totalNetBeforeExpenseStream;
  final Stream<double?> totalNetBeforeIncomeStream;
}

class _AllSpendingPastSpendingGraphState
    extends State<AllSpendingPastSpendingGraph> {
  Stream<List<TotalWithCount?>>? mergedStreamsIncome;
  Stream<List<TotalWithCount?>>? mergedStreamsExpense;
  Stream<List<TotalWithCount?>>? mergedStreamsNet;
  Stream<double?>? totalNetBeforeExpenseStream;
  Stream<double?>? totalNetBeforeIncomeStream;
  List<DateTimeRange> dateTimeRanges = [];
  int amountLoaded = 8;
  bool amountLoadedPressedOnce = false;
  _SpendingGraphStreamSnapshot? streamSnapshot;

  @override
  void initState() {
    Future.delayed(Duration.zero, () async {
      if (!mounted) return;
      _syncStreamsFromContext(notify: true);
    });
    super.initState();
  }

  _SpendingGraphStreamSnapshot _buildStreamSnapshot(
    AllWallets allWallets,
    int periodCount,
  ) {
    final List<DateTimeRange> ranges = [];
    for (int index = 0; index < periodCount; index++) {
      final DateTime datePast =
          getCycleDatePastToDetermineBudgetDate("", index);
      ranges.add(getCycleDateTimeRange("", currentDate: datePast));
    }
    final SearchFilters? filters = widget.searchFilters;
    final Object? selectedWalletPk = appStateSettings["selectedWalletPk"];
    final TransactionWallet? selectedWallet =
        allWallets.indexedByPk[selectedWalletPk];
    final Set<String> relevantCurrencies = {};
    for (final TransactionWallet wallet in allWallets.list) {
      final String? currency = wallet.currency;
      if (currency != null) relevantCurrencies.add(currency);
    }
    final String? selectedWalletCurrency = selectedWallet?.currency;
    if (selectedWalletCurrency != null) {
      relevantCurrencies.add(selectedWalletCurrency);
    }
    final List<String> sortedCurrencies = relevantCurrencies.toList()..sort();

    return _SpendingGraphStreamSnapshot(
      databaseRef: database,
      hasSearchFilters: filters != null,
      walletPks:
          filters == null ? null : List<String>.unmodifiable(filters.walletPks),
      categoryPks: filters == null
          ? null
          : List<String>.unmodifiable(filters.categoryPks),
      subcategoryPks: filters == null || filters.subcategoryPks == null
          ? null
          : List<String>.unmodifiable(filters.subcategoryPks!),
      budgetPks: filters == null
          ? null
          : List<String?>.unmodifiable(filters.budgetPks),
      excludedBudgetPks: filters == null
          ? null
          : List<String>.unmodifiable(filters.excludedBudgetPks),
      objectivePks: filters == null
          ? null
          : List<String?>.unmodifiable(filters.objectivePks),
      objectiveLoanPks: filters == null
          ? null
          : List<String?>.unmodifiable(filters.objectiveLoanPks),
      expenseIncome: filters == null
          ? null
          : List<ExpenseIncome>.unmodifiable(filters.expenseIncome),
      positiveCashFlow: filters?.positiveCashFlow,
      paidStatus: filters == null
          ? null
          : List<PaidStatus>.unmodifiable(filters.paidStatus),
      transactionTypes: filters == null
          ? null
          : List<TransactionSpecialType?>.unmodifiable(
              filters.transactionTypes),
      budgetTransactionFilters: filters == null
          ? null
          : List<BudgetTransactionFilters>.unmodifiable(
              filters.budgetTransactionFilters),
      methodAdded: filters == null
          ? null
          : List<MethodAdded?>.unmodifiable(filters.methodAdded),
      amountRangeStart: filters?.amountRange?.start,
      amountRangeEnd: filters?.amountRange?.end,
      searchQuery: filters?.searchQuery,
      titleContains: filters?.titleContains,
      noteContains: filters?.noteContains,
      periodRanges: List<DateTimeRange>.unmodifiable(ranges),
      amountLoaded: periodCount,
      wallets: List<_SpendingGraphWalletIdentity>.unmodifiable([
        for (final TransactionWallet wallet in allWallets.list)
          _SpendingGraphWalletIdentity(
            walletPk: wallet.walletPk,
            currency: wallet.currency,
          ),
      ]),
      selectedWalletPk: selectedWalletPk,
      selectedWalletExists: selectedWallet != null,
      selectedWalletCurrency: selectedWalletCurrency,
      currencyRates: List<_SpendingGraphCurrencyRate>.unmodifiable([
        for (final String currency in sortedCurrencies)
          _SpendingGraphCurrencyRate(
            currency,
            getCurrencyExchangeRate(currency),
          ),
      ]),
    );
  }

  _SpendingGraphStreams _createStreamBundle(
    _SpendingGraphStreamSnapshot snapshot,
    AllWallets allWallets,
  ) {
    final List<DateTimeRange> ranges =
        List<DateTimeRange>.of(snapshot.periodRanges);
    final List<Stream<TotalWithCount?>> watchedStreamsIncome = [];
    final List<Stream<TotalWithCount?>> watchedStreamsExpense = [];
    final List<Stream<TotalWithCount?>> watchedStreamsNet = [];

    for (final DateTimeRange budgetRange in ranges) {
      watchedStreamsIncome.add(
        database.watchTotalWithCountOfWallet(
          isIncome: true,
          includeBalanceCorrection: false,
          allWallets: allWallets,
          followCustomPeriodCycle: false,
          cycleSettingsExtension: "",
          searchFilters:
              widget.searchFilters?.copyWith(dateTimeRange: budgetRange),
        ),
      );
      watchedStreamsExpense.add(
        database.watchTotalWithCountOfWallet(
          isIncome: false,
          includeBalanceCorrection: false,
          allWallets: allWallets,
          followCustomPeriodCycle: false,
          cycleSettingsExtension: "",
          searchFilters:
              widget.searchFilters?.copyWith(dateTimeRange: budgetRange),
        ),
      );
      watchedStreamsNet.add(
        database.watchTotalWithCountOfWallet(
          isIncome: null,
          includeBalanceCorrection: true,
          allWallets: allWallets,
          followCustomPeriodCycle: false,
          cycleSettingsExtension: "",
          searchFilters:
              widget.searchFilters?.copyWith(dateTimeRange: budgetRange),
        ),
      );
    }

    final DateTime startDate =
        nullIfIndexOutOfRange(ranges, ranges.length - 1)?.start ??
            DateTime.now();
    return _SpendingGraphStreams(
      snapshot: snapshot,
      dateTimeRanges: ranges,
      mergedStreamsIncome: StreamZip(watchedStreamsIncome),
      mergedStreamsExpense: StreamZip(watchedStreamsExpense),
      mergedStreamsNet: StreamZip(watchedStreamsNet),
      totalNetBeforeExpenseStream: database.watchTotalNetBeforeStartDate(
        searchFilters: widget.searchFilters
            ?.copyWith(forceSetDateTimeRange: true, dateTimeRange: null),
        allWallets: allWallets,
        startDate: startDate,
        isIncome: false,
      ),
      totalNetBeforeIncomeStream: database.watchTotalNetBeforeStartDate(
        searchFilters: widget.searchFilters
            ?.copyWith(forceSetDateTimeRange: true, dateTimeRange: null),
        allWallets: allWallets,
        startDate: startDate,
        isIncome: true,
      ),
    );
  }

  void _applyStreams(_SpendingGraphStreams streams) {
    dateTimeRanges = streams.dateTimeRanges;
    mergedStreamsIncome = streams.mergedStreamsIncome;
    mergedStreamsExpense = streams.mergedStreamsExpense;
    mergedStreamsNet = streams.mergedStreamsNet;
    totalNetBeforeExpenseStream = streams.totalNetBeforeExpenseStream;
    totalNetBeforeIncomeStream = streams.totalNetBeforeIncomeStream;
    streamSnapshot = streams.snapshot;
  }

  void _syncStreamsFromContext({bool notify = false}) {
    final AllWallets allWallets =
        Provider.of<AllWallets>(context, listen: false);
    final _SpendingGraphStreamSnapshot snapshot =
        _buildStreamSnapshot(allWallets, amountLoaded);
    if (streamSnapshot != null && snapshot == streamSnapshot) return;
    final _SpendingGraphStreams streams =
        _createStreamBundle(snapshot, allWallets);
    if (notify) {
      setState(() {
        _applyStreams(streams);
      });
    } else {
      _applyStreams(streams);
    }
  }

  void _syncStreamsForBuild(AllWallets allWallets) {
    if (streamSnapshot == null) return;
    final _SpendingGraphStreamSnapshot snapshot =
        _buildStreamSnapshot(allWallets, amountLoaded);
    if (snapshot == streamSnapshot) return;
    _applyStreams(_createStreamBundle(snapshot, allWallets));
  }

  Widget buildSpendingHistorySummaryContainer({
    required int index,
    required Color containerColor,
    required DateTimeRange budgetRange,
    required double netSpending,
    required double incomeSpending,
    required double expenseSpending,
  }) {
    return FadeIn(
      duration: Duration(milliseconds: 400),
      child: Container(
        decoration: BoxDecoration(
          boxShadow: getPlatform() == PlatformOS.isIOS ||
                  appStateSettings["materialYou"]
              ? []
              : boxShadowCheck(boxShadowGeneral(context)),
        ),
        margin: getPlatform() == PlatformOS.isIOS
            ? EdgeInsetsDirectional.zero
            : EdgeInsetsDirectional.only(
                start: getHorizontalPaddingConstrained(
                      context,
                      enabled: enableDoubleColumn(context) == false,
                    ) +
                    13,
                end: getHorizontalPaddingConstrained(
                      context,
                      enabled: enableDoubleColumn(context) == false,
                    ) +
                    13,
                bottom: 10,
              ),
        child: AddTopAndBottomBorderIfIOS(
          enabled: getPlatform() == PlatformOS.isIOS,
          child: ClipRRect(
            borderRadius: BorderRadiusDirectional.circular(
                getPlatform() == PlatformOS.isIOS ? 0 : 18),
            child: Stack(
              children: [
                Tappable(
                  color: containerColor,
                  onTap: () {
                    widget.onEntryTapped(budgetRange, index);
                  },
                  child: Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                        horizontal: (getPlatform() == PlatformOS.isIOS
                                ? getHorizontalPaddingConstrained(
                                    context,
                                    enabled:
                                        enableDoubleColumn(context) == false,
                                  )
                                : 0) +
                            30,
                        vertical: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.max,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Flexible(
                                    child: TextFont(
                                      text: getPercentBetweenDates(budgetRange,
                                                  DateTime.now()) <=
                                              100
                                          ? "current-period".tr()
                                          : getWordedDateShortMore(
                                              budgetRange.start),
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      bottom: 2,
                                      start: 5,
                                    ),
                                    child: TextFont(
                                      text: budgetRange.start.year !=
                                              DateTime.now().year
                                          ? budgetRange.start.year.toString()
                                          : "",
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 2),
                              TextFont(
                                text: convertToMoney(
                                  Provider.of<AllWallets>(context),
                                  netSpending,
                                ),
                                fontSize: 16,
                                textAlign: TextAlign.start,
                                fontWeight: FontWeight.bold,
                                textColor:
                                    appStateSettings["netTotalsColorful"] ==
                                            true
                                        ? (netSpending == 0
                                            ? getColor(context, "black")
                                            : netSpending > 0
                                                ? getColor(
                                                    context, "incomeAmount")
                                                : getColor(
                                                    context, "expenseAmount"))
                                        : getColor(context, "black"),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            AmountWithColorAndArrow(
                              showIncomeArrow: true,
                              alwaysShowArrow: true,
                              totalSpent: expenseSpending.abs(),
                              isIncome: false,
                              fontSize: 16,
                              iconSize: 20,
                              iconWidth: 17,
                              textColor: getColor(context, "expenseAmount"),
                              bold: false,
                              countNumber: false,
                            ),
                            SizedBox(height: 3),
                            AmountWithColorAndArrow(
                              showIncomeArrow: true,
                              alwaysShowArrow: true,
                              totalSpent: incomeSpending.abs(),
                              isIncome: true,
                              fontSize: 16,
                              iconSize: 20,
                              iconWidth: 17,
                              textColor: getColor(context, "incomeAmount"),
                              bold: false,
                              countNumber: false,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (getPlatform() != PlatformOS.isIOS)
                  PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    child: AnimatedExpanded(
                      expand: widget.selectedDateTimeRange == budgetRange,
                      axis: Axis.horizontal,
                      child: Container(
                        width: 5,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget setupStreamBuilders(
    Widget builder({
      required double totalNetBefore,
      required double totalIncomeBefore,
      required double totalExpenseBefore,
      required List<TotalWithCount?> netData,
      required List<TotalWithCount?> incomeData,
      required List<TotalWithCount?> expenseData,
    }),
  ) {
    if (mergedStreamsIncome == null &&
        mergedStreamsExpense == null &&
        mergedStreamsNet == null)
      return SliverToBoxAdapter(child: SizedBox.shrink());
    return StreamBuilder<double?>(
      stream: totalNetBeforeExpenseStream,
      builder: (context, snapshotTotalExpenseBefore) {
        return StreamBuilder<double?>(
          stream: totalNetBeforeIncomeStream,
          builder: (context, snapshotTotalIncomeBefore) {
            double totalNetBefore = (snapshotTotalIncomeBefore.data ?? 0) +
                (snapshotTotalExpenseBefore.data ?? 0);
            double totalIncomeBefore = snapshotTotalIncomeBefore.data ?? 0;
            double totalExpenseBefore = snapshotTotalExpenseBefore.data ?? 0;
            return StreamBuilder<List<TotalWithCount?>>(
              stream: mergedStreamsNet,
              builder: (context, snapshotNet) {
                List<TotalWithCount?> netData = snapshotNet.data ?? [];
                return StreamBuilder<List<TotalWithCount?>>(
                  stream: mergedStreamsIncome,
                  builder: (context, snapshotIncome) {
                    List<TotalWithCount?> incomeData =
                        snapshotIncome.data ?? [];
                    return StreamBuilder<List<TotalWithCount?>>(
                      stream: mergedStreamsExpense,
                      builder: (context, snapshotExpense) {
                        List<TotalWithCount?> expenseData =
                            snapshotExpense.data ?? [];
                        if (expenseData.length <= 0 && incomeData.length <= 0)
                          return SliverToBoxAdapter(
                            child: SizedBox.shrink(),
                          );
                        return builder(
                          totalNetBefore: totalNetBefore,
                          totalIncomeBefore: totalIncomeBefore,
                          totalExpenseBefore: totalExpenseBefore,
                          netData: netData,
                          incomeData: incomeData,
                          expenseData: expenseData,
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AllWallets allWallets =
        Provider.of<AllWallets>(context, listen: true);
    _syncStreamsForBuild(allWallets);
    return setupStreamBuilders((
        {required expenseData,
        required incomeData,
        required netData,
        required totalExpenseBefore,
        required totalIncomeBefore,
        required totalNetBefore}) {
      double minimumYValue = 0.00000000001;
      List<List<FlSpot>> allSpots = [];
      if (widget.appStateSettingsNetAllSpendingTotal) {
        List<FlSpot> spots = [];
        double total = totalNetBefore;
        for (int i = netData.length - 1; i >= 0; i--) {
          double netSpending = (nullIfIndexOutOfRange(netData, i) ??
                  TotalWithCount(total: 0, count: 0))
              .total;

          total = total + netSpending;
          spots.add(FlSpot(
            netData.length - 1 - i.toDouble(),
            (total).abs() == 0 ? minimumYValue : total,
          ));
        }
        allSpots.add(spots);
      } else {
        List<FlSpot> spots = [];

        if ((expenseData.every((item) => item?.total == 0.0)) == false) {
          if (expenseData.toSet().length > 1) {
            for (int i = expenseData.length - 1; i >= 0; i--) {
              double expenseSpending = (nullIfIndexOutOfRange(expenseData, i) ??
                      TotalWithCount(total: 0, count: 0))
                  .total;

              spots.add(FlSpot(
                expenseData.length - 1 - i.toDouble(),
                expenseSpending.abs() == 0
                    ? minimumYValue
                    : expenseSpending.abs(),
              ));
            }
            allSpots.add(spots);
          }
        }

        if ((incomeData.every((item) => item?.total == 0.0)) == false) {
          spots = [];
          for (int i = incomeData.length - 1; i >= 0; i--) {
            if (incomeData[i] == null) continue;
            double incomeSpending = (nullIfIndexOutOfRange(incomeData, i) ??
                    TotalWithCount(total: 0, count: 0))
                .total;
            spots.add(FlSpot(
              incomeData.length - 1 - i.toDouble(),
              incomeSpending.abs() == 0 ? minimumYValue : incomeSpending.abs(),
            ));
          }
          allSpots.add(spots);
        }
      }

      return SliverStickyHeader(
        header: Transform.translate(
          offset: Offset(0, -1),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: Theme.of(context).colorScheme.background,
                child: FadeOutAndLockFeature(
                  hasInitiallyDismissed: allSpendingHistoryDismissedPremium,
                  actionAfter: () {
                    allSpendingHistoryDismissedPremium = true;
                  },
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                            vertical: 7, horizontal: 0),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 5),
                          child: ClipRRect(
                            child: BudgetHistoryLineGraph(
                              forceMinYIfPositive:
                                  widget.appStateSettingsNetAllSpendingTotal
                                      ? null
                                      : 0,
                              showDateOnHover: true,
                              onTouchedIndex: (index) {},
                              color: dynamicPastel(
                                context,
                                Theme.of(context).colorScheme.primary,
                                amountLight: 0.4,
                                amountDark: 0.2,
                              ),
                              dateRanges: dateTimeRanges,
                              lineColors: allSpots.length > 1
                                  ? [
                                      getColor(context, "expenseAmount"),
                                      getColor(context, "incomeAmount"),
                                    ]
                                  : null,
                              spots: allSpots,
                              horizontalLineAt: null,
                              budget: getCustomCycleTempBudget(""),
                              extraCategorySpots: {},
                              categoriesMapped: {},
                              loadAllEvenIfZero: amountLoadedPressedOnce,
                              setNoPastRegionsAreZero: (bool value) {
                                amountLoadedPressedOnce = true;
                              },
                            ),
                          ),
                        ),
                      ),
                      LoadMorePeriodsButton(
                        onPressed: () {
                          if (amountLoadedPressedOnce == false) {
                            setState(() {
                              amountLoadedPressedOnce = true;
                            });
                          } else {
                            int amountMoreToLoad =
                                getIsFullScreen(context) == false ? 3 : 5;
                            setState(() {
                              amountLoaded = amountLoaded + amountMoreToLoad;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, -1),
                child: Container(
                  height: 12,
                  foregroundDecoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Theme.of(context).colorScheme.background,
                        Theme.of(context)
                            .colorScheme
                            .background
                            .withOpacity(0.0),
                      ],
                      begin: AlignmentDirectional.topCenter,
                      end: AlignmentDirectional.bottomCenter,
                      stops: [0.1, 1],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        sliver: MultiSliver(
          children: [
            Builder(builder: (context) {
              double currentTotalNetSpending =
                  totalExpenseBefore + totalIncomeBefore;
              double currentTotalNetIncome = totalIncomeBefore;
              double currentTotalNetExpense = totalExpenseBefore;
              List<double> totalNetPoints = [];
              List<double> totalIncomePoints = [];
              List<double> totalExpensePoints = [];
              for (int i = amountLoaded - 1; i >= 0; i--) {
                double expenseSpending =
                    (nullIfIndexOutOfRange(expenseData, i) ??
                            TotalWithCount(total: 0, count: 0))
                        .total;
                double incomeSpending = (nullIfIndexOutOfRange(incomeData, i) ??
                        TotalWithCount(total: 0, count: 0))
                    .total;

                double netSpending = (nullIfIndexOutOfRange(netData, i) ??
                        TotalWithCount(total: 0, count: 0))
                    .total;

                if (widget.appStateSettingsNetAllSpendingTotal) {
                  currentTotalNetSpending += netSpending;
                  currentTotalNetIncome += incomeSpending;
                  currentTotalNetExpense += expenseSpending;
                } else {
                  currentTotalNetSpending = netSpending;
                  currentTotalNetIncome = incomeSpending;
                  currentTotalNetExpense = expenseSpending;
                }

                totalNetPoints.add(currentTotalNetSpending);
                totalIncomePoints.add(currentTotalNetIncome);
                totalExpensePoints.add(currentTotalNetExpense);
              }

              return SliverList(
                delegate: SliverChildBuilderDelegate(
                  (BuildContext context, int index) {
                    DateTime datePast = getDatePastToDetermineBudgetDate(
                        index, getCustomCycleTempBudget(""));
                    DateTimeRange budgetRange =
                        getCycleDateTimeRange("", currentDate: datePast);
                    Color containerColor = getPlatform() == PlatformOS.isIOS
                        ? widget.selectedDateTimeRange == budgetRange
                            ? Theme.of(context)
                                .colorScheme
                                .secondaryContainer
                                .withOpacity(0.3)
                            : Colors.transparent
                        : getColor(context, "standardContainerColor");

                    return buildSpendingHistorySummaryContainer(
                      index: index,
                      containerColor: containerColor,
                      budgetRange: budgetRange,
                      netSpending:
                          totalNetPoints[totalNetPoints.length - 1 - index],
                      incomeSpending: totalIncomePoints[
                          totalIncomePoints.length - 1 - index],
                      expenseSpending: totalExpensePoints[
                          totalExpensePoints.length - 1 - index],
                    );
                  },
                  childCount: amountLoaded,
                ),
              );
            }),
            SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: 45,
                    top: getPlatform() == PlatformOS.isIOS ? 10 : 0,
                  ),
                  child: LowKeyButton(
                    onTap: () {
                      if (amountLoadedPressedOnce == false) {
                        setState(() {
                          amountLoadedPressedOnce = true;
                        });
                      } else {
                        int amountMoreToLoad =
                            getIsFullScreen(context) == false ? 3 : 5;
                        setState(() {
                          amountLoaded = amountLoaded + amountMoreToLoad;
                        });
                      }
                    },
                    text: "view-more".tr(),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class SelectedPeriodHeaderLabel extends StatelessWidget {
  const SelectedPeriodHeaderLabel(
      {required this.color,
      required this.textColor,
      required this.text,
      required this.onTap,
      required this.iconData,
      super.key});
  final Color color;
  final Color textColor;
  final String text;
  final VoidCallback onTap;
  final IconData iconData;
  @override
  Widget build(BuildContext context) {
    return Tappable(
      color: color,
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.all(5),
              child: Icon(
                iconData,
                size: 24,
                color: textColor,
              ),
            ),
            SizedBox(
              width: 3,
            ),
            Flexible(
              child: TextFont(
                text: text,
                fontSize: 18.5,
                textColor: textColor,
                fontWeight: FontWeight.bold,
                maxLines: 2,
              ),
            )
          ],
        ),
      ),
      borderRadius: getPlatform() == PlatformOS.isIOS ? 10 : 15,
      onTap: onTap,
    );
  }
}

class AmountSpentEntryRow extends StatelessWidget {
  const AmountSpentEntryRow({
    super.key,
    required this.openPage,
    required this.textColor,
    required this.label,
    this.totalWithCountStream,
    this.totalWithCountStream2,
    this.streamFactory,
    this.streamKey,
    this.hide = false,
    this.forceShow = false,
    this.extraText,
    this.absolute = true,
    this.invertSign = false,
  }) : assert(totalWithCountStream != null || streamFactory != null);

  final Color textColor;
  final String label;
  final Widget openPage;
  final Stream<TotalWithCount?>? totalWithCountStream;
  final Stream<TotalWithCount?>? totalWithCountStream2;
  final Stream<TotalWithCount?> Function(CurrencyConversionSnapshot snapshot)?
      streamFactory;
  final Object? streamKey;
  final bool hide;
  final bool forceShow;
  final String? extraText;
  final bool absolute;
  final bool invertSign;

  Widget _buildRowContent(
    BuildContext context,
    TotalWithCount? data,
    CurrencyConversionSnapshot snapshot,
    bool hasData,
  ) {
    double totalSpent = absolute
        ? (data?.total ?? 0).abs()
        : (data?.total ?? 0) * (invertSign == true ? -1 : 1);
    int totalCount = data?.count ?? 0;
    return CustomContextMenu(
      buttonItems: [
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: () {
            ContextMenuController.removeAny();
            copyToClipboard(label +
                addAmountToString("", totalCount, extraText: extraText) +
                " • " +
                convertToMoney(
                  snapshot.allWallets,
                  totalSpent,
                  finalNumber: totalSpent.abs(),
                  decimals: snapshot.decimals,
                  appStateSettingsPassed: snapshot.settings,
                ));
          },
        ),
      ],
      tappableBuilder: (onLongPress) => AnimatedExpanded(
        axis: Axis.vertical,
        expand:
            forceShow || ((totalCount > 0 || totalSpent != 0) && hide == false),
        child: OpenContainerNavigation(
          borderRadius: 0,
          openPage: openPage,
          closedColor: getColor(context, "lightDarkAccentHeavyLight"),
          button: (openContainer) {
            return Tappable(
              color: getColor(context, "lightDarkAccentHeavyLight"),
              borderRadius: 0,
              child: Padding(
                padding:
                    const EdgeInsetsDirectional.symmetric(horizontal: 20, vertical: 6),
                child: Container(
                  child: Row(
                    mainAxisSize: MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return Row(
                              children: [
                                // Constrained box allows us to achieve a full width expander
                                // Constrained box allows for text wrapping/cut-off since we set a maxWidth
                                // We can get a layout that is more dynamic and looks like:
                                // [-----------------------Full Width-------------------------]
                                // [---Label----] [-------------------------------------------]
                                // [--------------------Label--------------------] [----------]
                                // Compared to
                                // [-----------------------Full Width-------------------------]
                                // [---------Expanded---------][--Flexible--]
                                // Where expanded is limited to 50%
                                // Can see this issue: https://stackoverflow.com/a/74310309
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxWidth: constraints.maxWidth - 10),
                                  child: TextFont(
                                    text: "",
                                    maxLines: 1,
                                    textAlign: TextAlign.start,
                                    richTextSpan: [
                                      TextSpan(
                                        text: label,
                                        style: TextStyle(
                                          fontSize: 18,
                                          color: getColor(context, "black"),
                                          fontFamily: appStateSettings["font"],
                                          fontFamilyFallback: ['Inter'],
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      TextSpan(
                                        text: addAmountToString(
                                            " ", totalCount,
                                            extraText: extraText),
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: getColor(context, "textLight"),
                                          fontFamily: appStateSettings["font"],
                                          fontFamilyFallback: ['Inter'],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    margin: EdgeInsetsDirectional.only(
                                        start: 10, end: 10, top: 1),
                                    height: 2,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .secondaryContainer
                                        .withOpacity(0.5),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      CountNumber(
                        lazyFirstRender: false,
                        count: totalSpent,
                        duration: Duration(milliseconds: 1000),
                        initialCount: 0,
                        decimals: snapshot.decimals,
                        conversionKey: snapshot.semanticKey,
                        textBuilder: (number) {
                          return TextFont(
                            textAlign: TextAlign.end,
                            text: convertToMoney(
                              snapshot.allWallets,
                              number,
                              finalNumber: totalSpent.abs(),
                              decimals: snapshot.decimals,
                              appStateSettingsPassed: snapshot.settings,
                            ),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            textColor: textColor,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              onTap: () async {
                openContainer();
              },
              onLongPress: onLongPress,
            );
          },
        ),
      ),
    );
  }

  Widget _buildStreamContent(BuildContext context) {
    final Stream<TotalWithCount?> Function(CurrencyConversionSnapshot)?
        factory = streamFactory;
    if (factory != null) {
      return ValueListenableBuilder<int>(
        valueListenable: currencySettingsVersion,
        builder: (context, _, __) {
          final CurrencyConversionSnapshot snapshot =
              CurrencyConversionSnapshot.capture(
            Provider.of<AllWallets>(context, listen: true),
          );
          return CurrencyConvertedStreamBuilder<TotalWithCount?>(
            snapshot: snapshot,
            streamKey: streamKey,
            streamFactory: factory,
            builder: _buildRowContent,
          );
        },
      );
    }
    final Stream<TotalWithCount?> primary = totalWithCountStream!;
    final Stream<TotalWithCount?> combined = combineTotalWithCountStreams(
      primary: primary,
      secondary: totalWithCountStream2,
    );
    return ValueListenableBuilder<int>(
      valueListenable: currencySettingsVersion,
      builder: (context, _, __) {
        final CurrencyConversionSnapshot snapshot =
            CurrencyConversionSnapshot.capture(
          Provider.of<AllWallets>(context, listen: true),
        );
        return CurrencyConvertedStreamBuilder<TotalWithCount?>(
          snapshot: snapshot,
          streamKey:
              'legacy:${identityHashCode(primary)}:${identityHashCode(totalWithCountStream2)}',
          streamFactory: (_) => combined,
          rebindOnSnapshotChange: false,
          builder: _buildRowContent,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return _buildStreamContent(context);
  }
}
