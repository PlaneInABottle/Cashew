import 'package:budget/colors.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/periodCyclePicker.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/transactionsAmountBox.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:timer_builder/timer_builder.dart';

class HomePageUpcomingTransactions extends StatelessWidget {
  const HomePageUpcomingTransactions({super.key});

  @override
  Widget build(BuildContext context) {
    return KeepAliveClientMixin(
      child: Padding(
        padding:
            const EdgeInsetsDirectional.only(bottom: 13, start: 13, end: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Since the query uses DateTime.now()
            // We need to refresh every so often to get new data...
            // Is there a better way to do this? listen to database updates?
            TimerBuilder.periodic(Duration(seconds: 5), builder: (context) {
              final String refreshBucket =
                  (DateTime.now().millisecondsSinceEpoch ~/ 5000).toString();
              return Expanded(
                child: TransactionsAmountBox(
                  openPage:
                      UpcomingOverdueTransactions(overdueTransactions: false),
                  label: "upcoming".tr(),
                  absolute: false,
                  showCashFlow: true,
                  streamKey:
                      'Upcoming|false|${identityHashCode(database)}|$refreshBucket|${_upcomingCycleSettingsSignature()}',
                  streamFactory: (snapshot) =>
                      database.watchTotalWithCountOfUpcomingOverdue(
                    allWallets: snapshot.allWallets,
                    isOverdueTransactions: false,
                    followCustomPeriodCycle: true,
                    cycleSettingsExtension: "OverdueUpcoming",
                  ),
                  textColor: getColor(context, "unPaidUpcoming"),
                  onLongPress: () async {
                    await openOverdueUpcomingSettings(context);
                    homePageStateKey.currentState?.refreshState();
                  },
                ),
              );
            }),
            SizedBox(width: 13),
            TimerBuilder.periodic(Duration(seconds: 5), builder: (context) {
              final String refreshBucket =
                  (DateTime.now().millisecondsSinceEpoch ~/ 5000).toString();
              return Expanded(
                child: TransactionsAmountBox(
                  openPage:
                      UpcomingOverdueTransactions(overdueTransactions: true),
                  label: "overdue".tr(),
                  absolute: false,
                  showCashFlow: true,
                  streamKey:
                      'Upcoming|true|${identityHashCode(database)}|$refreshBucket|${_upcomingCycleSettingsSignature()}',
                  streamFactory: (snapshot) =>
                      database.watchTotalWithCountOfUpcomingOverdue(
                    allWallets: snapshot.allWallets,
                    isOverdueTransactions: true,
                    followCustomPeriodCycle: true,
                    cycleSettingsExtension: "OverdueUpcoming",
                  ),
                  textColor: getColor(context, "unPaidOverdue"),
                  onLongPress: () async {
                    await openOverdueUpcomingSettings(context);
                    homePageStateKey.currentState?.refreshState();
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

Future openOverdueUpcomingSettings(BuildContext context) {
  return openBottomSheet(
    context,
    PopupFramework(
      title: "overdue-and-upcoming".tr(),
      subtitle: "applies-to-homepage".tr(),
      child: PeriodCyclePicker(cycleSettingsExtension: "OverdueUpcoming"),
    ),
  );
}


String _upcomingCycleSettingsSignature() {
  const extension = "OverdueUpcoming";
  return [
    for (final suffix in const [
      "selectedPeriodCycleType",
      "cyclePeriodLength",
      "cycleReoccurrence",
      "cycleStartDate",
      "customPeriodStartDate",
      "customPeriodEndDate",
      "customPeriodPastDays",
    ])
      appStateSettings["$suffix$extension"]?.toString(),
  ].join("|");
}
