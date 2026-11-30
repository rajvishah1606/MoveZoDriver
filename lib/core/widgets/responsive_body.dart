import 'package:flutter/material.dart';

import '../constants/design_metrics.dart';

/// Centres page content in a column no wider than [maxWidth], so a layout
/// designed for a 402 px phone frame doesn't stretch across tablets or
/// landscape. On phones it is a no-op.
class ResponsiveBody extends StatelessWidget {
  const ResponsiveBody({
    super.key,
    required this.child,
    this.maxWidth = DesignMetrics.maxContentWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}
