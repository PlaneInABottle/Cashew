import 'package:budget/colors.dart';
import 'package:budget/database/initializeDefaultDatabase.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/pages/editWalletsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectItems.dart';
import 'package:budget/widgets/walletEntry.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:budget/pages/addButton.dart';

class HomePageWalletSwitcher extends StatefulWidget {
  const HomePageWalletSwitcher({super.key});

  @override
  State<HomePageWalletSwitcher> createState() => _HomePageWalletSwitcherState();
}

class _HomePageWalletSwitcherState extends State<HomePageWalletSwitcher> {
  FinanceDatabase? _walletsDatabase;
  Stream<List<WalletWithDetails>>? _walletsStream;
  List<WalletWithDetails>? _lastWallets;
  final ScrollController _horizontalScrollController = ScrollController();
  final GlobalKey _viewportKey = GlobalKey();
  final Map<String, GlobalKey> _walletCardKeys = {};
  String? _lastEnsuredSelection;

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    super.dispose();
  }

  Stream<List<WalletWithDetails>> _walletsWatchStream() {
    if (_walletsStream == null || !identical(_walletsDatabase, database)) {
      _walletsDatabase = database;
      _walletsStream = database.watchAllWalletsWithDetails(
          homePageWidgetDisplay: HomePageWidgetDisplay.WalletSwitcher);
    }
    return _walletsStream!;
  }

  GlobalKey _walletCardKey(String walletPk) =>
      _walletCardKeys.putIfAbsent(walletPk, () => GlobalKey());

  void _ensureSelectedVisible(
      String? selectedPk, List<WalletWithDetails> wallets) {
    if (selectedPk == null) return;
    final String signature =
        '$selectedPk|${wallets.map((w) => w.wallet.walletPk).join(',')}';
    if (_lastEnsuredSelection == signature) return;
    _lastEnsuredSelection = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_horizontalScrollController.hasClients) return;
      final BuildContext? cardContext =
          _walletCardKeys[selectedPk]?.currentContext;
      final RenderBox? viewportBox =
          _viewportKey.currentContext?.findRenderObject() as RenderBox?;
      final RenderBox? cardBox =
          cardContext?.findRenderObject() as RenderBox?;
      if (cardBox == null ||
          viewportBox == null ||
          !cardBox.hasSize ||
          !viewportBox.hasSize) {
        _lastEnsuredSelection = null;
        return;
      }
      final Offset offset =
          cardBox.localToGlobal(Offset.zero, ancestor: viewportBox);
      final double left = offset.dx;
      final double right = left + cardBox.size.width;
      final double viewportWidth = viewportBox.size.width;
      const double margin = 7.0;
      double delta = 0;
      if (left < margin) {
        delta = left - margin;
      } else if (right > viewportWidth - margin) {
        delta = right - (viewportWidth - margin);
      }
      if (delta == 0) return;
      final ScrollPosition position = _horizontalScrollController.position;
      final double target = (position.pixels + delta)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      if ((target - position.pixels).abs() > 0.5) {
        _horizontalScrollController.jumpTo(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return KeepAliveClientMixin(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 13.0),
        child: StreamBuilder<List<WalletWithDetails>>(
          stream: _walletsWatchStream(),
          builder: (context, snapshot) {
            final List<WalletWithDetails>? wallets =
                snapshot.data ?? _lastWallets;
            if (wallets != null) {
              _lastWallets = wallets;
              final String? selectedPk =
                  Provider.of<SelectedWalletPk>(context).selectedWalletPk;
              _ensureSelectedVisible(selectedPk, wallets);
              return SingleChildScrollView(
                key: _viewportKey,
                controller: _horizontalScrollController,
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (WalletWithDetails walletDetails in wallets)
                      KeyedSubtree(
                        key: _walletCardKey(walletDetails.wallet.walletPk),
                        child: WalletEntry(
                          selected: selectedPk == walletDetails.wallet.walletPk,
                          walletWithDetails: walletDetails,
                        ),
                      ),
                    Stack(
                      children: [
                        SizedBox(
                          width: 130,
                          child: IgnorePointer(
                            child: Visibility(
                              maintainSize: true,
                              maintainAnimation: true,
                              maintainState: true,
                              child: Opacity(
                                opacity: 0,
                                child: WalletEntry(
                                  selected: false,
                                  walletWithDetails: WalletWithDetails(
                                    wallet: defaultWallet(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                                start: 6, end: 6),
                            child: AddButton(
                              onTap: () {
                                openBottomSheet(
                                  context,
                                  EditHomePagePinnedWalletsPopup(
                                    homePageWidgetDisplay:
                                        HomePageWidgetDisplay.WalletSwitcher,
                                  ),
                                  useCustomController: true,
                                );
                              },
                              labelUnder: "account".tr(),
                              icon: Icons.format_list_bulleted_add,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                clipBehavior: Clip.none,
                padding: EdgeInsetsDirectional.symmetric(horizontal: 7),
              );
            }
            return Container();
          },
        ),
      ),
    );
  }
}

class EditHomePagePinnedWalletsPopup extends StatelessWidget {
  const EditHomePagePinnedWalletsPopup({
    super.key,
    required this.homePageWidgetDisplay,
    this.includeFramework = true,
    this.highlightSelected = false,
    this.useCheckMarks = false,
    this.onAnySelected,
    this.allSelected = false,
    this.showCyclePicker = false,
  });

  final HomePageWidgetDisplay homePageWidgetDisplay;
  final bool includeFramework;
  final bool highlightSelected;
  final bool useCheckMarks;
  final Function? onAnySelected;
  final bool allSelected;
  final bool showCyclePicker;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransactionWallet>>(
      stream: database.getAllPinnedWallets(homePageWidgetDisplay).$1,
      builder: (context, snapshot2) {
        Map<String, TransactionWallet> walletsIndexedByPk =
            Provider.of<AllWallets>(context).indexedByPk;
        List<String> allWalletsPks = walletsIndexedByPk.keys.toList();
        List<TransactionWallet> allPinnedWallets = snapshot2.data ?? [];
        Widget child = Column(
          children: [
            if (allWalletsPks.length <= 0)
              NoResultsCreate(
                message: "no-accounts-found".tr(),
                buttonLabel: "create-account".tr(),
                route: AddWalletPage(
                  routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                ),
              ),
            if (snapshot2.hasData)
              SelectItems(
                allSelected: allSelected,
                highlightSelected: highlightSelected,
                syncWithInitial: true,
                checkboxCustomIconSelected:
                    useCheckMarks ? null : Icons.push_pin_rounded,
                checkboxCustomIconUnselected:
                    useCheckMarks ? null : Icons.push_pin_outlined,
                items: allWalletsPks,
                getColor: (walletPk, selected) {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  return HexColor(wallet?.colour,
                          defaultColor: Theme.of(context).colorScheme.primary)
                      .withOpacity(selected == true ? 0.7 : 0.5);
                },
                displayFilter: (walletPk) {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  return wallet?.name;
                },
                initialItems: [
                  for (TransactionWallet wallet in allPinnedWallets)
                    wallet.walletPk.toString()
                ],
                onChangedSingleItem: (walletPk) async {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  if (wallet != null) {
                    List<HomePageWidgetDisplay> currentList =
                        wallet.homePageWidgetDisplay ?? [];
                    if (currentList.contains(homePageWidgetDisplay)) {
                      currentList.remove(homePageWidgetDisplay);
                    } else {
                      currentList.add(homePageWidgetDisplay);
                    }
                    await database.createOrUpdateWallet(
                      wallet.copyWith(
                          homePageWidgetDisplay: Value(currentList)),
                    );
                  }
                  if (onAnySelected != null) onAnySelected!();
                },
                onLongPress: (String walletPk) async {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  pushRoute(
                    context,
                    AddWalletPage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                      wallet: wallet,
                    ),
                  );
                },
              ),
            if (allWalletsPks.length > 0 && includeFramework == true)
              AddButton(
                onTap: () {},
                height: 50,
                width: null,
                margin: const EdgeInsetsDirectional.only(
                  start: 13,
                  end: 13,
                  bottom: 13,
                  top: 13,
                ),
                openPage: AddWalletPage(
                  routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                ),
                afterOpenPage: () {
                  Future.delayed(Duration(milliseconds: 100), () {
                    bottomSheetControllerGlobalCustomAssigned?.snapToExtent(0);
                  });
                },
              ),
            if (homePageWidgetDisplay == HomePageWidgetDisplay.WalletList &&
                Provider.of<AllWallets>(context).allContainSameCurrency() ==
                    false &&
                Provider.of<AllWallets>(context)
                        .containsMultipleAccountsWithSameCurrency() ==
                    true)
              HorizontalBreakAbove(
                enabled: true,
                child: SettingsContainerSwitch(
                  enableBorderRadius: true,
                  title: "currency-total".tr(),
                  description: "currency-total-description".tr(),
                  onSwitched: (value) {
                    updateSettings("walletsListCurrencyBreakdown", value,
                        updateGlobalState: false, pagesNeedingRefresh: [1]);
                  },
                  initialValue:
                      appStateSettings["walletsListCurrencyBreakdown"],
                  icon: appStateSettings["outlinedIcons"]
                      ? Icons.view_list_outlined
                      : Icons.view_list_rounded,
                ),
              ),
            // if (showCyclePicker &&
            //         homePageWidgetDisplay ==
            //             HomePageWidgetDisplay.WalletSwitcher ||
            //     homePageWidgetDisplay == HomePageWidgetDisplay.WalletList)
            //   HorizontalBreakAbove(
            //     enabled: true,
            //     child: Column(
            //       children: [
            //         Padding(
            //           padding: const EdgeInsetsDirectional.only(
            //               bottom: 10, start: 15, end: 15, top: 4),
            //           child: TextFont(
            //             text: "customize-period-for-account-totals".tr(),
            //             textAlign: TextAlign.center,
            //             fontSize: 16,
            //             textColor: getColor(context, "black").withOpacity(0.8),
            //           ),
            //         ),
            //         PeriodCyclePicker(
            //           cycleSettingsExtension: homePageWidgetDisplay ==
            //                   HomePageWidgetDisplay.WalletSwitcher
            //               ? "Wallets"
            //               : homePageWidgetDisplay ==
            //                       HomePageWidgetDisplay.WalletList
            //                   ? "WalletsList"
            //                   : "",
            //         ),
            //       ],
            //     ),
            //   ),
          ],
        );
        if (includeFramework) {
          return PopupFramework(
            title: "select-accounts".tr(),
            outsideExtraWidget: OutsideExtraWidgetIconButton(
              tooltip: "edit-accounts".tr(),
              iconData: appStateSettings["outlinedIcons"]
                  ? Icons.edit_outlined
                  : Icons.edit_rounded,
              onPressed: () async {
                pushRoute(context, EditWalletsPage());
              },
            ),
            child: child,
          );
        } else {
          return child;
        }
      },
    );
  }
}
