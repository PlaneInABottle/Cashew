import 'package:budget/database/tables.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/countNumber.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('simultaneous balances settle without repeated text builds',
      (tester) async {
    appStateSettings['numberCountUpAnimation'] = true;
    appStateSettings['batterySaver'] = false;
    final amounts = <int, List<double>>{};
    Future<void> show(double target, {bool reduced = false}) async {
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Provider<AllWallets>.value(
          value: AllWallets(list: [], indexedByPk: {}),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(children: [
              for (int i = 1; i <= 10; i++)
                CountNumber(
                  count: target * i,
                  decimals: 2,
                  textBuilder: (value) {
                    (amounts[i] ??= []).add(value);
                    return Text(value.toStringAsFixed(2));
                  },
                ),
            ]),
          ),
        ),
      ));
    }

    await show(125.75);
    for (var frame = 0; frame < 64; frame++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    final builds =
        amounts.values.fold<int>(0, (sum, values) => sum + values.length);
    debugPrint('10 balance labels, 64 frames: $builds builds');
    expect(amounts[1]!.last, 125.75);
    expect(builds, inExclusiveRange(10, 400));
    await show(100);
    await tester.pump(const Duration(milliseconds: 80));
    expect(amounts[1]!.last, inInclusiveRange(100, 125.75));
    await show(-12.25);
    await tester.pumpAndSettle();
    expect(amounts[1]!.last, -12.25);
    await show(15, reduced: true);
    expect(amounts[1]!.last, 15);
    expect(tester.binding.hasScheduledFrame, isFalse);
    appStateSettings['batterySaver'] = true;
    await show(-0.005);
    expect(amounts[1]!.last, -0.005);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
