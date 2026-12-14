import 'package:easy_localization/easy_localization.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_images.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';

class ProfileSectionTitle extends StatelessWidget {
  const ProfileSectionTitle(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      top: DesignMetrics.sectionGap + 9,
      bottom: 10,
    ),
    child: AppLocalizedText(
      label,
      style: TextStyle(
        fontFamily: Fonts.satoshiBold,
        fontSize: Fonts.sizeBold,
        fontWeight: FontWeight.w700,
        color: colorregulartext,
      ),
    ),
  );
}

class ProfilePageHeader extends StatelessWidget {
  const ProfilePageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title;
  final String subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.chevron_left_rounded),
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: colorSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
                side: BorderSide(color: colorborder),
              ),
            ),
          ),
        ),
        // Kept clear of the 32px buttons on both sides.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLocalizedText(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: Fonts.sizeBold,
                  color: colorregulartext,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
        if (action != null)
          Align(alignment: Alignment.centerRight, child: action!),
      ],
    ),
  );
}

class ProfileReadOnlyField extends StatelessWidget {
  const ProfileReadOnlyField({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.trailing,
  });
  final String label;
  final String value;
  final IconData? icon;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(minHeight: DesignMetrics.fieldHeight),
    padding: const EdgeInsets.symmetric(
      horizontal: DesignMetrics.fieldHorizontalPadding,
      vertical: DesignMetrics.fieldVerticalPadding,
    ),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
      border: Border.all(color: colorborder),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppLocalizedText(
                label,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              const SizedBox(height: 4),
              AppLocalizedText(
                value.isEmpty ? '—' : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorregulartext,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (icon != null)
          Icon(icon, size: 20, color: colorDarkGrey),
      ],
    ),
  );
}

class ProfileMenuCard extends StatelessWidget {
  const ProfileMenuCard({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(
      horizontal: DesignMetrics.cardHorizontalPadding,
      vertical: DesignMetrics.cardVerticalPadding,
    ),
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: colorbackgroundForBox,
      borderRadius: BorderRadius.circular(DesignMetrics.cardRadius),
    ),
    child: Column(children: children),
  );
}

class ProfileMenuRow extends StatelessWidget {
  const ProfileMenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailingTextColor,
    this.trailing,
    this.below,
    this.onTap,
    this.showDivider = true,
    this.showChevron = true,
  }) : assert(
         trailingText == null || trailing == null,
         'Use either trailingText or trailing, not both.',
       );
  final String icon;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Color? trailingTextColor;
  final Widget? trailing;

  /// Shown under the subtitle at the text's full width (e.g. a status chip).
  final Widget? below;
  final VoidCallback? onTap;
  final bool showDivider;

  /// The 20px arrow at the row's end; the design omits it on rows that show
  /// a status badge instead (e.g. a verified GSTIN).
  final bool showChevron;

  // Figma "Profile / Business" row: a 42px row with a 32px icon circle
  // holding a 20px icon, 10px to the text, and a 20px arrow. Rows are
  // separated by 10px, a full-width 1px divider, then 10px.
  static const double _rowHeight = 42;
  static const double _iconCircle = 32;
  static const double _iconSize = 20;
  static const double _iconGap = 10;
  static const double _chevronSize = 20;
  static const double _dividerGap = 10;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _rowHeight),
          child: Row(
            children: [
              Container(
                width: _iconCircle,
                height: _iconCircle,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: iconSurface,
                  shape: BoxShape.circle,
                ),
                // The blue icons are tinted lighter to read on dark circles.
                child: Image.asset(
                  icon,
                  width: _iconSize,
                  height: _iconSize,
                  color: AppPalette.isDark ? colorsecondary : null,
                ),
              ),
              const SizedBox(width: _iconGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiBold,
                        fontSize: Fonts.sizeRegular,
                        fontWeight: FontWeight.w700,
                        color: colorregulartext,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      AppLocalizedText(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: Fonts.satoshiRegular,
                          fontSize: Fonts.sizeRegular,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                    if (below != null) ...[const SizedBox(height: 4), below!],
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (trailingText != null)
                AppLocalizedText(
                  trailingText!,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeCaption,
                    color: trailingTextColor ?? colorsecondary,
                  ),
                ),
              if (showChevron) ...[
                // Figma: 1px between the trailing text and the arrow.
                const SizedBox(width: 1),
                Image.asset(
                  CommonImages.Arrow_right,
                  width: _chevronSize,
                  height: _chevronSize,
                  // The dark chevron disappears on dark cards.
                  color: AppPalette.isDark ? colorRegularSubText : null,
                ),
              ],
            ],
          ),
        ),
      ),
      if (showDivider)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: _dividerGap),
          child: Divider(height: 1, color: themed(0xFFF3F3F3)),
        ),
    ],
  );
}

/// Green "VERIFIED" badge from the profile design: a 61×18 pill on a menu
/// row, or the 37×15 [compact] chip beside the profile name.
class ProfileVerifiedBadge extends StatelessWidget {
  const ProfileVerifiedBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    padding: compact
        ? const EdgeInsets.symmetric(horizontal: 3.8, vertical: 3.8)
        : const EdgeInsets.symmetric(horizontal: 14, vertical: 5.1),
    decoration: BoxDecoration(
      color: themed(0xFFE3F6E5),
      borderRadius: BorderRadius.circular(3),
    ),
    child: AppLocalizedText(
      'profile_verified'.tr(),
      style: TextStyle(
        fontSize: Fonts.sizeCaption,
        fontWeight: FontWeight.w700,
        color: themed(0xFF2BB500),
      ),
    ),
  );
}
