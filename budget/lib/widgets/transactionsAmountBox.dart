import 'dart:async';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/countNumber.dart';
import 'package:budget/widgets/currencyConvertedStreamBuilder.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// If you just added an upcoming transaction and mark it as paid, it will not show up here
// This is because the query transactionsAmountStream needs to be updated to have the new DateTime.now(),
// as it won't catch the new transaction amount!

class TransactionsAmountBox extends StatelessWidget {
  const TransactionsAmountBox({
    this.openPage,
    this.onLongPress,
    required this.label,
    this.totalWithCountStream,
    this.streamFactory,
    this.streamKey,
    this.conversionSnapshot,
    this.totalWithCountStream2,
    required this.textColor,
    this.absolute = true,
    this.showCashFlow = false,
    this.invertSign = false,
    this.getTextColor,
    this.currencyKey,
    super.key,
  }) : assert(totalWithCountStream != null || streamFactory != null);
  final Widget? openPage;
  final Function? onLongPress;
  final String label;
  final Stream<TotalWithCount?>? totalWithCountStream;
  final Stream<TotalWithCount?> Function(CurrencyConversionSnapshot snapshot)?
      streamFactory;
  final Object? streamKey;
  final CurrencyConversionSnapshot? conversionSnapshot;
  final Stream<TotalWithCount?>? totalWithCountStream2;
  final Color textColor;
  final bool absolute;
  final bool showCashFlow;
  final bool invertSign;
  final String? currencyKey;
  final Function(double)? getTextColor;

  Widget _buildAmountContent(
    BuildContext context,
    TotalWithCount? data,
    CurrencyConversionSnapshot snapshot,
    bool hasData,
  ) {
    double totalSpent = data?.total ?? 0;
    int totalCount = data?.count ?? 0;
    double finalAmount = !hasData || data == null
        ? 0
        : absolute == true
            ? (totalSpent).abs()
            : totalSpent * (invertSign == true ? -1 : 1);
    final String? displayCurrencyKey = currencyKey ?? snapshot.selectedCurrency;
    Widget cashFlowLine(String label, double amount, String color) {
      final formatted = convertToMoney(
        snapshot.allWallets,
        amount,
        currencyKey: displayCurrencyKey,
        decimals: snapshot.decimals,
        appStateSettingsPassed: snapshot.settings,
      );
      return TextFont(
        text: '$label: $formatted',
        textColor: getColor(context, color),
        fontSize: 14,
        fontWeight: FontWeight.bold,
        textAlign: TextAlign.center,
        autoSizeText: true,
        minFontSize: 10,
        maxLines: 1,
      );
    }

    return Column(
      children: [
        CountNumber(
          count: finalAmount,
          duration: Duration(milliseconds: 1000),
          initialCount: (0),
          decimals: snapshot.decimals,
          conversionKey: snapshot.semanticKey,
          textBuilder: (number) {
            return TextFont(
              text: convertToMoney(
                snapshot.allWallets,
                number,
                currencyKey: displayCurrencyKey,
                addCurrencyName: currencyKey != null,
                finalNumber: finalAmount,
                decimals: snapshot.decimals,
                appStateSettingsPassed: snapshot.settings,
              ),
              textColor: getTextColor != null
                  ? getTextColor!(totalSpent)
                  : textColor,
              fontWeight: FontWeight.bold,
              textAlign: TextAlign.center,
              autoSizeText: true,
              fontSize: 21,
              maxFontSize: 21,
              minFontSize: 10,
              maxLines: 1,
            );
          },
        ),
        if (showCashFlow) ...[
          SizedBox(height: 4),
          cashFlowLine("income".tr(), data?.income ?? 0, "incomeAmount"),
          cashFlowLine("expense".tr(), data?.expense ?? 0, "expenseAmount"),
        ],
        SizedBox(height: 6),
        TextFont(
          maxLines: 2,
          text: totalCount.toString() +
              " " +
              localizedCountLabel(context, totalCount, "transaction",
                  "transactions",
                  lowerCase: true),
          fontSize: 13,
          textAlign: TextAlign.center,
          textColor: getColor(context, "textLight"),
        ),
      ],
    );
  }

  Widget _buildStreamContent(
    BuildContext context,
    CurrencyConversionSnapshot snapshot,
  ) {
    final Stream<TotalWithCount?> Function(CurrencyConversionSnapshot)?
        factory = streamFactory;
    if (factory != null) {
      return CurrencyConvertedStreamBuilder<TotalWithCount?>(
        snapshot: snapshot,
        streamKey: streamKey,
        streamFactory: factory,
        builder: _buildAmountContent,
      );
    }
    final Stream<TotalWithCount?> primary = totalWithCountStream!;
    final Stream<TotalWithCount?>? secondary = totalWithCountStream2;
    final Stream<TotalWithCount?> stream = combineTotalWithCountStreams(
      primary: primary,
      secondary: secondary,
    );
    return CurrencyConvertedStreamBuilder<TotalWithCount?>(
      snapshot: snapshot,
      streamKey:
          'legacy:${identityHashCode(primary)}:${identityHashCode(secondary)}',
      streamFactory: (_) => stream,
      rebindOnSnapshotChange: false,
      builder: _buildAmountContent,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration:
          BoxDecoration(boxShadow: boxShadowCheck(boxShadowGeneral(context))),
      child: OpenContainerNavigation(
        closedColor: getColor(context, "lightDarkAccentHeavyLight"),
        openPage: openPage ?? SizedBox.shrink(),
        borderRadius: 15,
        button: (openContainer) {
          return Tappable(
            color: getColor(context, "lightDarkAccentHeavyLight"),
            onTap: () {
              if (openPage != null) openContainer();
            },
            onLongPress: () {
              if (onLongPress != null) onLongPress!();
            },
            child: Container(
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 15, vertical: 17),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFont(
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      text: label,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    SizedBox(height: 6),
                    ValueListenableBuilder<int>(
                      valueListenable: currencySettingsVersion,
                      builder: (context, _, __) {
                        final CurrencyConversionSnapshot snapshot =
                            conversionSnapshot ??
                                CurrencyConversionSnapshot.capture(
                                    Provider.of<AllWallets>(context,
                                        listen: true));
                        return _buildStreamContent(context, snapshot);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
