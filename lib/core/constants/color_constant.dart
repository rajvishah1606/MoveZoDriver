import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

export '../theme/app_palette.dart'
    show AppPalette, themed, themedInk, colorSurface;

/// Figma-backed MoveZo colour tokens.
///
/// Keep UI colour decisions here so screens and reusable widgets stay in sync.
// abstract final class ColorContext {
//   static const Color primary = Color(0xFF1E40AF);
//   static const Color secondary = Color(0xFF1648FF);
//   static const Color gradientEnd = Color(0xFF262AC1);
//   static const Color background = Color(0xFFF9F9F9);
//   static const Color surface = Color(0xFFFEFFFE);
//   static const Color surfacePure = Color(0xFFFFFFFF);
//   static const Color text = Color(0xFF1F1F1F);
//   static const Color textSecondary = Color(0xFF75787E);
//   static const Color otpText = Color(0xFF121A2C);
//   static const Color fieldLabel = Color(0xFF4F4F53);
//   static const Color border = Color(0xFFEFEFEF);
//   static const Color otpBorder = Color(0xFF9EA1A8);
//   static const Color otpFocusRing = Color(0x1F000ACD);
//   static const Color iconSurface = Color(0xFFEFF1FD);
//   static const Color success = Color(0xFF51C452);
//   static const Color error = Color(0xFFE03131);
//
//   static const LinearGradient primaryGradient = LinearGradient(
//     begin: Alignment.topCenter,
//     end: Alignment.bottomCenter,
//     colors: [secondary, gradientEnd],
//   );
// }
//
// // Existing names are intentionally preserved for the current screens and API
// // flows. They now resolve to the shared Figma tokens above.
// Color colorPrimary = ColorContext.primary;
// Color colorsecondary = ColorContext.secondary;
// Color colorbackground = ColorContext.background;
// Color colorbackgroundForBox = ColorContext.surface;
// Color colortextDark = const Color(0xFF0D1B2A);
// Color colortext = const Color(0xFF4C4C4C);
// Color colorregulartext = ColorContext.text;
// Color colorWhite = ColorContext.surfacePure;
// Color colorGreen = ColorContext.success;
// Color colorLightOrange = const Color(0xFFFFF9F2);
// Color colorDarkGrey = const Color(0xFF9E9E9E);
// Color colorLightGrey = const Color(0xFFF2F2F2);
// Color colorBlack = const Color(0xFF000000);
// Color colorblacklight = const Color(0xFF333333);
// Color colorLightBlack = const Color(0xFF5D5D5D);
// Color colorborder = const Color(0xFFC7C5CC);
// Color colorborderlight = const Color(0xFF777777);
// Color colorPlaceHolder = ColorContext.fieldLabel;
// Color colorInputBorder = ColorContext.border;
// Color get shimmerBaseColor => themed(0xFFE0E0E0);
// Color get shimmerHighlightColor => themed(0xFFF5F5F5);
//
// LinearGradient primaryGradient = ColorContext.primaryGradient;

// Visible Figma footer effects: black 10%/-1/1 and black 9%/-2/2.
const movezoBottomSurfaceShadows = <BoxShadow>[
  BoxShadow(color: Color(0x1A000000), offset: Offset(0, -1), blurRadius: 1),
  BoxShadow(color: Color(0x17000000), offset: Offset(0, -2), blurRadius: 2),
];
const movezoBottomSurfaceDecoration = BoxDecoration(
  color: Colors.white,
  boxShadow: movezoBottomSurfaceShadows,
);

// The brand blues are dark enough that text and icons in them disappear on
// dark cards; dark mode lifts them (white text on them stays readable).
Color get colorPrimary =>
    AppPalette.isDark ? const Color(0xFF6B8CFF) : const Color(0xFF1E40AF);
Color get colorsecondary =>
    AppPalette.isDark ? const Color(0xFF4D74FF) : const Color(0xFF1648FF);
Color get colorbackground => AppPalette.background(const Color(0xFFF9F9F9));
Color get colorbackgroundForBox => themed(0xFFFEFFFE);
Color get colortextDark => themed(0xFF0D1B2A);
Color get colortext => themed(0xFF4C4C4C);
// Bold text (titles, headings, values) across every screen.
Color get colorregulartext => themed(0xFF1F1F1F);
// Regular/secondary text (subtitles, descriptions, hints) across every screen.
Color get colorRegularSubText => themed(0xFF75787E);
// Foreground on brand colours; surfaces use colorSurface.
const Color colorWhite = Color(0xffffffff);
Color get colorGreen => themed(0xff51c452);

/// Status text colours that keep 4.5:1 contrast on white and on their tinted
/// cards in light mode, and on dark cards in dark mode (themed() keeps
/// saturated colours as they are, which would be dark on dark).
Color get colorStatusGreen =>
    AppPalette.isDark ? const Color(0xFF5FD38A) : const Color(0xFF17733A);
Color get colorStatusAmber =>
    AppPalette.isDark ? const Color(0xFFF2B54A) : const Color(0xFF945800);
Color get colorLightOrange => themed(0xfffff9f2);
Color get colorDarkGrey => themed(0xff9e9e9e);
Color get colorLightGrey => themed(0xfff2f2f2);
Color get colorBlack => themed(0xff000000);
Color get colorblacklight => themed(0xff333333);
Color get colorLightBlack => themed(0xFF5D5D5D);
Color get colorborder => themed(0xffC7C5CC);
Color get colorborderlight => themed(0xff777777);
Color get colorDashedBorder => themed(0xffE1E1E1);
Color get colorPlaceHolder => themed(0xff4F4F53);
Color get colorLabel => themed(0xff5D5D5D);
Color get colorAppBarButtonBorder => themed(0xFFEFEFEF);
Color get colorAppBarSubtitle => colorRegularSubText;
Color get shimmerBaseColor => themed(0xFFE0E0E0);
Color get shimmerHighlightColor => themed(0xFFF5F5F5);

// Vehicle selection design tokens.
//const Color vehicleCardColor = Color(0xFFFFFFFF);
Color get vehicleSelectedCardColor => themed(0xFFF1F4FF);
Color get vehicleSelectedGradientStartColor => themed(0x1A1648FF);
Color get vehicleSelectedGradientEndColor => themed(0x001648FF);
Color get vehicleCardBorderColor => themed(0xFFF0F0F0);
Color get vehicleTitleColor => themed(0xFF202124);
Color get vehicleBodyColor => themed(0xFF4F4F53);
Color get vehicleChipColor => themed(0xFFDDE2FF);
Color get vehicleChipTextColor => themed(0xFF2439C8);
Color get vehicleSavingColor => themed(0xFF15931B);
Color get vehicleSavingBackgroundColor => themed(0xFFDDF5D9);
Color get vehicleCardShadowColor => themed(0x12000000);
Color get vehicleSelectedAmbientShadowColor => themed(0x26000000);
Color get vehicleSelectedShadowColor => themed(0x241648FF);
Color get vehicleCapacityIconBackgroundColor => themed(0xFFF0F2FF);
Color get iconSurface => themed(0xFFEFF1FD);
Color get error => themed(0xFFE03131);

// const double vehicleTitleFontSize = 16;
// // const double vehicleBodyFontSize = 10;
// const double vehicleEstimateLabelFontSize = 12;
// const double vehiclePriceFontSize = 20;

LinearGradient primaryGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF1648FF), Color(0xFF262AC1)],
);
