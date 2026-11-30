import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/design_metrics.dart';

/// Reusable Figma surface used by auth, KYC, profile and detail screens.
class MovezoSurfaceCard extends StatelessWidget {
  const MovezoSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(
      horizontal: DesignMetrics.cardHorizontalPadding,
      vertical: DesignMetrics.cardVerticalPadding,
    ),
    this.margin,
    this.border,
    this.radius = DesignMetrics.cardRadius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Border? border;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: margin,
    padding: padding,
    decoration: BoxDecoration(
      color: colorbackgroundForBox,
      borderRadius: BorderRadius.circular(radius),
      border: border,
    ),
    child: child,
  );
}
