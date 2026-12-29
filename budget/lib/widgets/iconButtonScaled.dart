import 'package:budget/widgets/tappable.dart';
import 'package:flutter/material.dart';

class IconButtonScaled extends StatelessWidget {
  const IconButtonScaled({
    this.tooltip,
    this.semanticsLabel,
    required this.iconData,
    required this.iconSize,
    required this.scale,
    required this.onTap,
    this.padding = const EdgeInsetsDirectional.all(8.0),
    this.minimumTapTargetSize = 0,
    super.key,
  });
  final String? tooltip;
  final String? semanticsLabel;
  final IconData iconData;
  final double iconSize;
  final double scale;
  final VoidCallback onTap;
  final EdgeInsetsDirectional padding;
  final double minimumTapTargetSize;

  @override
  Widget build(BuildContext context) {
    Widget visual = Transform.scale(
      scale: scale,
      child: ClipRRect(
        borderRadius: BorderRadiusDirectional.circular(100),
        child: Padding(
          padding: padding,
          child: Icon(
            iconData,
            size: iconSize,
          ),
        ),
      ),
    );
    Widget widget = Semantics(
      button: true,
      label: semanticsLabel ?? tooltip,
      child: Tappable(
        color: Colors.transparent,
        borderRadius: 100,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: minimumTapTargetSize,
            minHeight: minimumTapTargetSize,
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: visual),
        ),
      ),
    );
    if (tooltip != null) {
      return Tooltip(
        message: tooltip!,
        excludeFromSemantics: true,
        child: widget,
      );
    }
    return widget;
  }
}
