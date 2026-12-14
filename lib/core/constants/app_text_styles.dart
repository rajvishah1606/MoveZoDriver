import 'package:flutter/material.dart';

import 'color_constant.dart';
import 'common_font.dart';

/// Default text styles reused by every screen.
///
/// Bold text uses [colorregulartext]; regular text uses [colorRegularSubText]
/// (#75787E). Use `.copyWith(...)` for one-off size or height tweaks.
abstract final class AppTextStyles {
  static TextStyle get bold => TextStyle(
    fontFamily: Fonts.satoshiBold,
    fontSize: Fonts.sizeBold,
    fontWeight: FontWeight.w700,
    color: colorregulartext,
  );

  static final TextStyle regular = TextStyle(
    fontFamily: Fonts.satoshiRegular,
    fontSize: Fonts.sizeRegular,
    fontWeight: FontWeight.w400,
    color: colorRegularSubText,
  );

  /// Large page title under the logo on auth / KYC screens.
  static TextStyle get pageTitle =>
      bold.copyWith(fontSize: Fonts.sizeHeading, height: 23 / 20);
}
