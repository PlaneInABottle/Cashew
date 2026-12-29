import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/countNumber.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:flutter/material.dart';
import 'package:provider/src/provider.dart';

import 'incomeAmountArrow.dart';

class TransactionEntryAmount extends StatelessWidget {
  const TransactionEntryAmount({
    required this.transaction,
    required this.showOtherCurrency,
    required this.unsetCustomCurrency,
    super.key,
  });
  final Transaction transaction;
  final bool showOtherCurrency;
  final bool unsetCustomCurrency;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: currencySettingsVersion,
      builder: (context, _, __) => _buildConverted(context),
    );
  }

  Widget _buildConverted(BuildContext context) {
    final AllWallets allWallets = Provider.of<AllWallets>(context, listen: true);
    final CurrencyConversionSnapshot conversion =
        CurrencyConversionSnapshot.capture(allWallets);
    final TransactionWallet? transactionWallet =
        allWallets.indexedByPk[transaction.walletFk];
    final String locale = Localizations.localeOf(context).toLanguageTag();
    double count = transaction.amount.abs() *
        conversion.amountRatioForWalletPk(transaction.walletFk);
    final String? foreignText = transaction.foreignAmount != null &&
            transaction.foreignCurrency != null
        ? convertForeignAmountToMoney(
            transaction.foreignAmount!,
            currencyKey: transaction.foreignCurrency!,
            decimals: foreignAmountDisplayDecimals(
              transaction.foreignAmount!,
              transactionWallet?.decimals ?? 2,
            ),
            localeOverride: locale,
          )
        : null;
    final String otherCurrencyText = convertToMoney(
      allWallets,
      transaction.amount.abs(),
      decimals: transactionWallet?.decimals ?? 2,
      allDecimals: true,
      currencyKey: transactionWallet?.currency,
      addCurrencyName: true,
      localeOverride: locale,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            CountNumber(
              count: count,
              duration: Duration(milliseconds: 1000),
              initialCount: count,
              decimals: conversion.decimals,
              conversionKey: conversion.semanticKey,
              textBuilder: (number) {
                return Row(
                  children: [
                    AnimatedSizeSwitcher(
                      child:
                          ((transaction.type == TransactionSpecialType.credit ||
                                      transaction.type ==
                                          TransactionSpecialType.debt) &&
                                  transaction.paid == false)
                              ? SizedBox.shrink()
                              : IncomeOutcomeArrow(
                                  isIncome: transaction.income,
                                  color: getTransactionAmountColor(
                                    context,
                                    transaction,
                                  ),
                                  width: 15,
                                  iconSize: 24,
                                ),
                    ),
                    TextFont(
                      text: (transaction.foreignAmount != null &&
                                  transaction.exchangeConfirmedAt == null
                              ? '≈ '
                              : '') +
                          convertToMoney(
                            conversion.allWallets,
                            number,
                            currencyKey: conversion.selectedCurrency,
                            decimals: conversion.decimals,
                            appStateSettingsPassed: conversion.settings,
                            finalNumber: count,
                            localeOverride: locale,
                          ),
                      fontSize: 19 - (showOtherCurrency ? 1 : 0),
                      fontWeight: FontWeight.bold,
                      textColor:
                          getTransactionAmountColor(context, transaction),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        // Keep the foreign original visible in every currency display mode,
        // but never repeat the exact wallet line.
        if (foreignText != null &&
            (!showOtherCurrency || foreignText != otherCurrencyText))
          TextFont(
            key: const Key('transaction-foreign-original'),
            text: foreignText,
            fontSize: 12,
            maxLines: 1,
          ),
        AnimatedSizeSwitcher(
          child: showOtherCurrency
              ? TextFont(
                  key: ValueKey(1),
                  text: otherCurrencyText,
                  fontSize: 12,
                  textColor: getTransactionAmountColor(context, transaction),
                )
              : Container(
                  key: ValueKey(0),
                ),
        ),
      ],
    );
  }
}

Color getTransactionAmountColor(BuildContext context, Transaction transaction) {
  Color color = transaction.objectiveLoanFk != null && transaction.paid
      ? transaction.income
          ? getColor(context, "unPaidOverdue")
          : getColor(context, "unPaidUpcoming")
      : (transaction.type == TransactionSpecialType.credit ||
                  transaction.type == TransactionSpecialType.debt) &&
              transaction.paid
          ? transaction.type == TransactionSpecialType.credit
              ? getColor(context, "unPaidUpcoming")
              : transaction.type == TransactionSpecialType.debt
                  ? getColor(context, "unPaidOverdue")
                  : getColor(context, "textLight")
          : (transaction.type == TransactionSpecialType.credit ||
                      transaction.type == TransactionSpecialType.debt) &&
                  transaction.paid == false
              ? getColor(context, "textLight")
              : transaction.paid
                  ? transaction.income == true
                      ? getColor(context, "incomeAmount")
                      : getColor(context, "expenseAmount")
                  : transaction.skipPaid
                      ? getColor(context, "textLight")
                      : transaction.dateCreated.millisecondsSinceEpoch <=
                              DateTime.now().millisecondsSinceEpoch
                          ? getColor(context, "textLight")
                          // getColor(context, "unPaidOverdue")
                          : getColor(context, "textLight");
  if (transaction.paid == true && transaction.categoryFk == "0") {
    if (appStateSettings["balanceTransferAmountColor"] == "no-color") {
      return getColor(context, "black").withOpacity(0.95);
    } else {
      return dynamicPastel(context, color,
          inverse: true, amountLight: 0.3, amountDark: 0.25);
    }
  }
  return color;
}
