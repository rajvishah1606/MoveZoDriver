import 'package:flutter/material.dart';

/// Dimensions measured from the 402 px wide MoveZo Figma frames.
abstract final class DesignMetrics {
  static const double frameWidth = 402;
  static const double pageGutter = 25;
  static const double contentWidth = 352;

  /// Widest a page's content column grows (tablets, landscape).
  static const double maxContentWidth = 600;

  static const double cardRadius = 10;
  static const double cardHorizontalPadding = 14;
  static const double cardVerticalPadding = 15;
  static const double sectionGap = 15;

  static const double fieldHeight = 50;
  static const double fieldRadius = 7;
  static const double fieldHorizontalPadding = 10;
  static const double fieldVerticalPadding = 8;

  /// Every action button, and the smaller one used inside cards. The customer
  /// app uses the same values (`MovezoLayout`).
  static const double controlHeight = 45;
  static const double compactButtonHeight = 36;
  static const double controlRadius = 10;

  /// Every button's corner radius, as in the Figma frames.
  static const double buttonRadius = 10;
  static const double compactIconSize = 32;

  // Logo spacing shared by every logo screen (login, signup, OTP, KYC...).
  static const double logoTopSpacing = 60;
  static const double logoBottomSpacing = 45;
  static const double logoWidth = 176;

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(
    horizontal: pageGutter,
  );
}
