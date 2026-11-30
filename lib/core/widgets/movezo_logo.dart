import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/common_images.dart';
import '../constants/design_metrics.dart';
import '../theme/app_palette.dart';

class MovezoLogo extends StatelessWidget {
  const MovezoLogo({
    super.key,
    this.widthFactor = 0.62,
    this.minWidth = 180,
    this.maxWidth = 250,
    this.adaptToDarkMode = true,
    this.partner = false,
  });

  /// The "MoveZo Partner" logo (login, registration, OTP, KYC) instead of
  /// the MoveZo logo the splash shows.
  final bool partner;

  /// Inverts the dark lettering on dark backgrounds; off over photos.
  final bool adaptToDarkMode;

  /// Smart invert (invert + 180° hue rotation): black lettering turns white
  /// and the blue mark stays blue, lighter.
  static const _darkModeFilter = ColorFilter.matrix([
    0.574, -1.43, -0.144, 0, 255, //
    -0.426, -0.43, -0.144, 0, 255, //
    -0.426, -1.43, 0.856, 0, 255, //
    0, 0, 0, 1, 0,
  ]);

  // Exact cropped aspect ratio of the high-resolution Figma export.
  static const double aspectRatio = 2180 / 960;

  /// movezoPartner.png, cropped to the logo's edges.
  static const double partnerAspectRatio = 1200 / 581;

  final double widthFactor;
  final double minWidth;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    final width = math.min(
      maxWidth,
      math.max(minWidth, shortestSide * widthFactor),
    );
    // The Partner logo is taller for its width; it keeps the MoveZo logo's
    // height (a little narrower) so the screens below don't shift.
    final height = width / aspectRatio;
    final logoWidth = partner ? height * partnerAspectRatio : width;
    final logo = Semantics(
      image: true,
      label: partner ? 'MoveZo Partner' : 'MoveZo',
      child: SizedBox(
        width: logoWidth,
        height: height,
        child: Image.asset(
          partner ? CommonImages.movezoPartner : CommonImages.movzologo,
          width: logoWidth,
          height: height,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
    if (!adaptToDarkMode || !AppPalette.isDark) return logo;
    return ColorFiltered(colorFilter: _darkModeFilter, child: logo);
  }
}

/// Logo block reused by every logo screen (login, signup, OTP, KYC, splash).
///
/// Spans the full width so the logo sits exactly in the horizontal centre, and
/// adds equal-feeling space above and below it. The spacing scales with the
/// screen height (Figma frame is 844 high) so small and tall phones both look
/// balanced.
class MovezoLogoSection extends StatelessWidget {
  const MovezoLogoSection({
    super.key,
    this.logoWidth = DesignMetrics.logoWidth,
    this.topSpacing = DesignMetrics.logoTopSpacing,
    this.bottomSpacing = DesignMetrics.logoBottomSpacing,
    this.adaptToDarkMode = true,
    this.partner = false,
  });

  /// See [MovezoLogo.partner].
  final bool partner;
  final double logoWidth;
  final bool adaptToDarkMode;
  final double topSpacing;
  final double bottomSpacing;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).height / 700).clamp(0.75, 1.25);
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: EdgeInsets.only(
          top: topSpacing * scale,
          bottom: bottomSpacing * scale,
        ),
        child: Align(
          alignment: Alignment.center,
          child: MovezoLogo(
            minWidth: logoWidth,
            maxWidth: logoWidth,
            adaptToDarkMode: adaptToDarkMode,
            partner: partner,
          ),
        ),
      ),
    );
  }
}
