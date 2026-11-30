import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/design_metrics.dart';

/// The Figma popup "Close" button (`Frame 1331`, `Frame 1329`): a 32px
/// bordered square holding a 20px icon.
class MovezoSheetCloseButton extends StatelessWidget {
  const MovezoSheetCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  static const size = 32.0;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(DesignMetrics.buttonRadius);
    return Tooltip(
      message: MaterialLocalizations.of(context).closeButtonTooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: radius,
            border: Border.all(color: colorAppBarButtonBorder),
          ),
          child: Icon(Icons.close_rounded, size: 20, color: colorregulartext),
        ),
      ),
    );
  }
}
