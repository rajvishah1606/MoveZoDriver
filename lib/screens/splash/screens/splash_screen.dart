import 'package:movezodriver/core/widgets/app_localized_text.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';

import '../../../core/constants/common_images.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/widgets/movezo_logo.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/services/shared_preferences.dart';
import '../../language/screens/language_select_screen.dart';
import '../../login/screens/login_screen.dart';
import '../provider/splash_provider.dart';
import '../widgets/benefit_arc.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => SplashProvider(),
      child: Consumer<SplashProvider>(
        builder: (context, provider, child) {
          final currentItem = provider.onboardingPages[provider.currentPage];
          final title = currentItem.titleKey.tr();
          final subtitle = currentItem.subtitleKey.tr();
          // The word shown in blue, per language.
          final highlightedTitle =
              (provider.currentPage == 1
                      ? 'ob_title_2_highlight'
                      : 'ob_title_3_highlight')
                  .tr();

          // Text and cards sit on the onboarding photos (white
          // backgrounds), so this screen keeps its light design in dark mode.
          return Scaffold(
            backgroundColor: colorWhite,
            body: SafeArea(
              child: Stack(
                children: [
                  /// IMAGE ONLY
                  PageView.builder(
                    controller: provider.pageController,
                    itemCount: provider.onboardingPages.length,
                    onPageChanged: provider.updatePage,
                    itemBuilder: (context, index) {
                      return Image.asset(
                        provider.onboardingPages[index].imagePath,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.high,
                      );
                    },
                  ),

                  /// CONTENT (FIXED)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 25),
                    child: Column(
                      children: [
                        /// MoveZo Partner logo on the first page (ss3).
                        if (provider.currentPage == 0)
                          const MovezoLogoSection(
                            logoWidth: 220,
                            adaptToDarkMode: false,
                            partner: true,
                          )
                        else ...[
                          const SizedBox(height: 50),
                          Align(
                            alignment: Alignment.topLeft,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Each title line stays whole (e.g. "Delivering
                                // Possibilities"): the text only breaks where
                                // the title has a line break, and the title
                                // scales down a little when a line is wider
                                // than the screen (narrow phone, large text).
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.topLeft,
                                  child: RichText(
                                    textScaler: MediaQuery.textScalerOf(
                                      context,
                                    ).clamp(maxScaleFactor: 1.15),
                                    text: TextSpan(
                                      style: TextStyle(
                                        fontSize: Fonts.sizeDisplay,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: Fonts.satoshiBold,
                                        height: 34 / 30,
                                        color: Colors.black,
                                      ),
                                      children: _highlightText(
                                        title,
                                        highlightedTitle,
                                        // Light design in dark mode too.
                                        _lightPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                RichText(
                                  textScaler: MediaQuery.textScalerOf(
                                    context,
                                  ).clamp(maxScaleFactor: 1.15),
                                  text: TextSpan(
                                    style: TextStyle(
                                      fontSize: Fonts.sizeRegular,
                                      color: const Color(0xFF4C4C4C),
                                      height: 14 / Fonts.sizeRegular,
                                      fontWeight: FontWeight.w400,
                                      fontFamily: Fonts.satoshiRegular,
                                    ),
                                    children: provider.currentPage == 2
                                        ? _highlightText(
                                            subtitle,
                                            'ob_subtitle_3_highlight'.tr(),
                                            _lightSecondary,
                                            italic: true,
                                          )
                                        : [TextSpan(text: subtitle)],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 25),
                          if (provider.currentPage == 1)
                            const _LogisticsBenefitsOverlay(),
                          if (provider.currentPage == 2)
                            const _DeliveryBenefitsOverlay(),
                        ],

                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            provider.onboardingPages.length,
                            (index) => AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: const EdgeInsets.symmetric(
                                horizontal: 4.5,
                              ),
                              width: provider.currentPage == index ? 22 : 12,
                              height: 6,
                              decoration: BoxDecoration(
                                color: provider.currentPage == index
                                    ? _lightPrimary
                                    : Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),

                        // Figma: 19px from the dots to the button.
                        const SizedBox(height: 19),

                        /// BUTTON
                        // Figma: a 261 x 45 button, centred.
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 261),
                            child: MovezoPrimaryButton(
                              label: currentItem.buttonTextKey.tr(),
                              onPressed: () {
                                provider.nextPage(context, () async {
                                  // First launch: pick the language before
                                  // Login.
                                  final chosen =
                                      await AppPreferences.isLanguageSelected();
                                  if (!context.mounted) return;
                                  AppNavigator.pushReplacementRoute(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => chosen
                                          ? const LoginScreen()
                                          : const LanguageSelectScreen(),
                                    ),
                                  );
                                });
                              },
                            ),
                          ),
                        ),

                        // Figma: 53px below the button, 34px of it the home
                        // indicator area the SafeArea already covers.
                        const SizedBox(height: 19),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The light-mode blues: this screen keeps its light design in dark mode.
const _lightPrimary = Color(0xFF1E40AF);
const _lightSecondary = Color(0xFF1648FF);

List<InlineSpan> _highlightText(
  String text,
  String highlightedText,
  Color color, {
  bool italic = false,
}) {
  final start = text.indexOf(highlightedText);
  if (start < 0) return [TextSpan(text: text)];
  final end = start + highlightedText.length;
  final style = TextStyle(color: color, fontWeight: FontWeight.w700);
  return [
    if (start > 0) TextSpan(text: text.substring(0, start)),
    // Satoshi ships no italic face, so the font's own italic may not draw:
    // skew the glyphs to get a real slant on every platform.
    if (italic)
      WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Transform(
          transform: Matrix4.skewX(-0.2),
          alignment: Alignment.bottomCenter,
          child: Text(
            text.substring(start, end),
            style: style.copyWith(
              fontSize: Fonts.sizeRegular,
              height: 14 / Fonts.sizeRegular,
              fontFamily: Fonts.satoshiBold,
            ),
          ),
        ),
      )
    else
      TextSpan(text: text.substring(start, end), style: style),
    if (end < text.length) TextSpan(text: text.substring(end)),
  ];
}

class _LogisticsBenefitsOverlay extends StatelessWidget {
  const _LogisticsBenefitsOverlay();

  // Figma `iPhone 17 - 13`, relative to the top-left of the 352px content
  // column and Easy Booking's top: three 50px cards of 119 / 137 / 137px.
  static const _bookingWidth = 119.0;
  static const _bookingRight = 70.0;
  static const _trackingWidth = 137.0;
  static const _trackingTop = 81.0;
  static const _safeWidth = 137.0;
  // Safe & Reliable hangs 7px past the right page gutter.
  static const _safeRight = -7.0;
  static const _safeTop = 141.0;
  static const _cardHeight = 50.0;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: BenefitArc.maxOverlayWidth),
        child: SizedBox(
          height: _safeTop + _cardHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final bookingLeft = width - _bookingRight - _bookingWidth;
              final safeLeft = width - _safeRight - _safeWidth;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Figma: the dashed arc leaves 8px above the Real-time
                  // card (53px in), passes 21px below the top of Easy
                  // Booking's middle, and meets Safe & Reliable 9px above it
                  // (106px in). It is beneath the cards, so Easy Booking
                  // covers its middle.
                  Positioned.fill(
                    child: BenefitArc(
                      start: const Offset(53, _trackingTop - 8),
                      through: Offset(bookingLeft + _bookingWidth / 2, 21),
                      end: Offset(safeLeft + 106, _safeTop - 9),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: _bookingRight,
                    child: const _BenefitCard(
                      width: _bookingWidth,
                      icon: CommonImages.Sale,
                      title: 'ob_benefit_booking',
                      subtitle: 'ob_benefit_booking_desc',
                    ),
                  ),
                  const Positioned(
                    top: _trackingTop,
                    left: 0,
                    child: _BenefitCard(
                      width: _trackingWidth,
                      icon: CommonImages.Sale,
                      title: 'ob_benefit_tracking',
                      subtitle: 'ob_benefit_tracking_desc',
                    ),
                  ),
                  const Positioned(
                    top: _safeTop,
                    right: _safeRight,
                    child: _BenefitCard(
                      width: _safeWidth,
                      icon: CommonImages.Sale,
                      title: 'ob_benefit_safe',
                      subtitle: 'ob_benefit_safe_desc',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A Figma benefit card: 10px padding, a 23px blue tile holding a 15px
/// icon, 4px to the text, an 11px title over up to two 8px lines.
class _BenefitCard extends StatelessWidget {
  const _BenefitCard({
    required this.width,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final double width;
  final String icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 23,
            height: 23,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _lightSecondary,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Image.asset(
              icon,
              width: 15,
              height: 15,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Shrinks a little rather than cutting a long title (e.g. in
                // Hindi or Gujarati).
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AppLocalizedText(
                    title.tr(),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: Fonts.sizeCaption,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1F1F1F),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                AppLocalizedText(
                  subtitle.tr(),
                  style: const TextStyle(
                    fontSize: Fonts.sizeCaption,
                    height: 1,
                    color: Color(0xFF1F1F1F),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryBenefitsOverlay extends StatelessWidget {
  const _DeliveryBenefitsOverlay();

  /// Figma `iPhone 17 - 14`: 85px-wide items.
  static const _itemWidth = 85.0;

  /// The least room kept for a divider between two items.
  static const _minDividerGap = 16.0;

  @override
  Widget build(BuildContext context) {
    // Items are spread across the column with 1px dividers centred between
    // them, 10px in from the page gutter.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 85px, or narrower on a small phone so the row never overflows.
          final itemWidth = ((constraints.maxWidth - 2 * _minDividerGap) / 3)
              .clamp(0.0, _itemWidth);
          return Row(
            // The tiles line up at the top whatever their labels wrap to.
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _FeatureItem(
                width: itemWidth,
                icon: CommonImages.onTimeDelivery,
                iconSize: 26,
                label: 'ob_feature_on_time',
              ),
              const Expanded(child: _FeatureDivider()),
              _FeatureItem(
                width: itemWidth,
                icon: CommonImages.rupees,
                iconSize: 23,
                label: 'ob_feature_best_price',
              ),
              const Expanded(child: _FeatureDivider()),
              _FeatureItem(
                width: itemWidth,
                icon: CommonImages.supportServices,
                iconSize: 26,
                label: 'ob_feature_support',
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FeatureDivider extends StatelessWidget {
  const _FeatureDivider();

  @override
  Widget build(BuildContext context) {
    // Figma: 4px below the top of the 50px tiles.
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Center(
        child: Container(width: 1, height: 74, color: const Color(0xFFE7E7E7)),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({
    required this.width,
    required this.icon,
    required this.iconSize,
    required this.label,
  });

  final double width;
  final String icon;
  final double iconSize;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        children: [
          // Figma: a 50px tile, the label 10px below it.
          Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Image.asset(
              icon,
              color: _lightSecondary,
              width: iconSize,
              height: iconSize,
            ),
          ),
          const SizedBox(height: 10),
          AppLocalizedText(
            label.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              height: 1.05,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1F1F1F),
            ),
          ),
        ],
      ),
    );
  }
}
