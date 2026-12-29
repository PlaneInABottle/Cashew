import 'dart:async';

import 'package:budget/database/tables.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

typedef ConvertedStreamWidgetBuilder<T> = Widget Function(
  BuildContext context,
  T? data,
  CurrencyConversionSnapshot snapshot,
  bool hasData,
);

/// Combines two converted summary streams with the same additive semantics
/// previously used by [DoubleTotalWithCountStreamBuilder].
Stream<TotalWithCount?> combineTotalWithCountStreams({
  required Stream<TotalWithCount?> primary,
  Stream<TotalWithCount?>? secondary,
}) {
  if (secondary == null) return primary;
  late StreamController<TotalWithCount?> controller;
  StreamSubscription<TotalWithCount?>? primarySubscription;
  StreamSubscription<TotalWithCount?>? secondarySubscription;
  TotalWithCount? latestPrimary;
  TotalWithCount? latestSecondary;
  bool hasPrimary = false;
  bool hasSecondary = false;
  void emit() {
    if (controller.isClosed || (!hasPrimary && !hasSecondary)) return;
    controller.add(TotalWithCount(
      total: (latestPrimary?.total ?? 0) + (latestSecondary?.total ?? 0),
      count: (latestPrimary?.count ?? 0) + (latestSecondary?.count ?? 0),
    ));
  }

  controller = StreamController<TotalWithCount?>(
    onListen: () {
      primarySubscription = primary.listen((data) {
        if (controller.isClosed) return;
        latestPrimary = data;
        hasPrimary = true;
        emit();
      }, onError: (Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      });
      secondarySubscription = secondary.listen((data) {
        if (controller.isClosed) return;
        latestSecondary = data;
        hasSecondary = true;
        emit();
      }, onError: (Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      });
    },
    onCancel: () async {
      await primarySubscription?.cancel();
      await secondarySubscription?.cancel();
    },
  );
  return controller.stream;
}

/// Subscribes to a database stream once per semantic stream/currency snapshot
/// key. While a new key is loading, the last consistent data and its captured
/// conversion snapshot stay rendered together so amounts can never mix units.
class CurrencyConvertedStreamBuilder<T> extends StatefulWidget {
  const CurrencyConvertedStreamBuilder({
    super.key,
    required this.snapshot,
    required this.streamKey,
    required this.streamFactory,
    required this.builder,
    this.rebindOnSnapshotChange = true,
    this.resetDataOnStreamKeyChange = false,
  });

  final CurrencyConversionSnapshot snapshot;
  final Object? streamKey;
  final Stream<T> Function(CurrencyConversionSnapshot snapshot) streamFactory;
  final ConvertedStreamWidgetBuilder<T> builder;

  /// Direct stream callers cannot rebuild their source with a new conversion
  /// snapshot, so they opt out of re-listening under mismatched units.
  final bool rebindOnSnapshotChange;

  /// When true, old stream data is hidden as soon as the semantic stream key
  /// changes, preventing data from one query (for example an expense budget)
  /// being interpreted under another query (for example an income budget).
  final bool resetDataOnStreamKeyChange;

  @override
  State<CurrencyConvertedStreamBuilder<T>> createState() =>
      _CurrencyConvertedStreamBuilderState<T>();
}

class _CurrencyConvertedStreamBuilderState<T>
    extends State<CurrencyConvertedStreamBuilder<T>> {
  StreamSubscription<T>? _subscription;
  Object? _activeStreamKey;
  String? _activeSnapshotKey;
  CurrencyConversionSnapshot? _dataSnapshot;
  T? _data;
  bool _hasData = false;
  bool _hasError = false;
  int _generation = 0;
  bool _binding = false;

  bool get _needsRebind =>
      _activeStreamKey != widget.streamKey ||
      (widget.rebindOnSnapshotChange &&
          _activeSnapshotKey != widget.snapshot.semanticKey);

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant CurrencyConvertedStreamBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_needsRebind) {
      final bool streamKeyChanged = _activeStreamKey != widget.streamKey;
      _bind(
        clearData: widget.resetDataOnStreamKeyChange && streamKeyChanged,
      );
    }
  }

  void _bind({bool clearData = false}) {
    final int generation = ++_generation;
    final StreamSubscription<T>? previousSubscription = _subscription;
    _subscription = null;
    previousSubscription?.cancel();
    _activeStreamKey = widget.streamKey;
    _activeSnapshotKey = widget.snapshot.semanticKey;
    _hasError = false;
    if (clearData) {
      _data = null;
      _dataSnapshot = null;
      _hasData = false;
    }
    final CurrencyConversionSnapshot snapshot = widget.snapshot;
    final Stream<T> stream;
    try {
      stream = widget.streamFactory(snapshot);
    } catch (_) {
      _hasError = true;
      _data = null;
      _dataSnapshot = null;
      _hasData = false;
      return;
    }
    _binding = true;
    try {
      _subscription = stream.listen(
        (data) {
          if (!mounted || generation != _generation) return;
          if (_binding) {
            _data = data;
            _dataSnapshot = snapshot;
            _hasData = true;
            _hasError = false;
          } else {
            setState(() {
              _data = data;
              _dataSnapshot = snapshot;
              _hasData = true;
              _hasError = false;
            });
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!mounted || generation != _generation) return;
          if (_binding) {
            _hasError = true;
            _data = null;
            _dataSnapshot = null;
            _hasData = false;
          } else {
            setState(() {
              _hasError = true;
              _data = null;
              _dataSnapshot = null;
              _hasData = false;
            });
          }
        },
      );
    } catch (_) {
      _hasError = true;
      _data = null;
      _dataSnapshot = null;
      _hasData = false;
    } finally {
      _binding = false;
    }
  }

  void _retry() {
    if (!mounted) return;
    setState(() {
      _bind(clearData: true);
    });
  }

  @override
  void dispose() {
    _generation++;
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }

  Widget _buildError(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      key: const Key('currency-converted-stream-error'),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 24,
            color: theme.colorScheme.error,
          ),
          const SizedBox(height: 6),
          Text(
            "transactions-load-error".tr(),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            key: const Key('currency-converted-stream-retry'),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: Text("retry".tr()),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) return _buildError(context);
    if (_hasData && _dataSnapshot != null) {
      return widget.builder(context, _data, _dataSnapshot!, true);
    }
    return widget.builder(context, null, widget.snapshot, false);
  }
}
