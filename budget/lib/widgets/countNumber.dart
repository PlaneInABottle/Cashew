import 'dart:math';

import 'package:budget/database/tables.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

class CountNumber extends StatefulWidget {
  const CountNumber({
    Key? key,
    required this.count,
    required this.textBuilder,
    this.fontSize = 16,
    this.duration = const Duration(milliseconds: 1000),
    this.curve = Curves.easeOutQuint,
    this.initialCount = 0,
    this.decimals,
    this.lazyFirstRender = true,
    this.conversionKey,
  }) : super(key: key);

  final double count;
  final Widget Function(double amount) textBuilder;
  final double fontSize;
  final Duration duration;
  final Curve curve;
  final double initialCount;
  final int? decimals;
  final bool lazyFirstRender;
  final Object? conversionKey;

  @override
  State<CountNumber> createState() => _CountNumberState();
}

class _CountNumberState extends State<CountNumber> {
  double? previousAmount;
  Object? previousConversionKey;

  @override
  Widget build(BuildContext context) {
    final first = previousAmount == null;
    final start = previousAmount ?? widget.initialCount;
    final conversionChanged =
        !first && previousConversionKey != widget.conversionKey;
    previousAmount = widget.count;
    previousConversionKey = widget.conversionKey;
    if (appStateSettings["numberCountUpAnimation"] == false ||
        appStateSettings["batterySaver"] == true ||
        MediaQuery.disableAnimationsOf(context) ||
        conversionChanged ||
        !widget.count.isFinite ||
        !start.isFinite ||
        (first && widget.lazyFirstRender && start == widget.count)) {
      return widget.textBuilder(widget.count);
    }

    final precision = widget.decimals ??
        Provider.of<AllWallets>(context)
            .indexedByPk[appStateSettings["selectedWalletPk"]]
            ?.decimals ??
        2;
    final scale = widget.count == widget.count.truncateToDouble() &&
            start == start.truncateToDouble()
        ? 1.0
        : pow(10, precision).toDouble();
    const limit = Duration(milliseconds: 450);
    // Keep the tween in wallet units even when precision changes mid-flight.
    // Cache only for this build so theme and currency changes always apply.
    double? lastValue;
    Widget? label;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: start, end: widget.count),
      duration: widget.duration > limit ? limit : widget.duration,
      curve: widget.curve,
      builder: (context, amount, _) {
        final value = amount == widget.count
            ? widget.count
            : (amount * scale).roundToDouble() / scale;
        if (value != lastValue) {
          lastValue = value;
          label = widget.textBuilder(value);
        }
        return label!;
      },
    );
  }
}
