import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';

/// Shared Figma field state:
/// Float field labels only when focused or filled.
abstract final class MovezoFieldDecoration {
  static InputDecoration build({
    required String label,
    Widget? suffixIcon,
    String? counterText,
  }) => InputDecoration(
    labelText: label,
    labelStyle: TextStyle(
      color: colorregulartext,
      fontFamily: Fonts.satoshiRegular,
      fontSize: Fonts.sizeRegular,
      fontWeight: FontWeight.w500,
      height: 1,
    ),
    floatingLabelStyle: TextStyle(
      color: colorregulartext,
      fontFamily: Fonts.satoshiRegular,
      fontSize: Fonts.sizeRegular / 0.75,
      fontWeight: FontWeight.w500,
      height: 1,
    ),
    floatingLabelBehavior: FloatingLabelBehavior.auto,
    suffixIcon: suffixIcon,
    counterText: counterText,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    errorBorder: InputBorder.none,
    focusedErrorBorder: InputBorder.none,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: DesignMetrics.fieldHorizontalPadding,
      vertical: DesignMetrics.fieldVerticalPadding,
    ),
    errorStyle: const TextStyle(fontSize: 0, height: 0),
  );
}
