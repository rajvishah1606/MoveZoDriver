import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

class DriverPageHeader extends StatelessWidget {
  const DriverPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.onBack,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: onBack ?? () => Navigator.maybePop(context),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colorSurface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: themed(0xFFEDEDED)),
                ),
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 21,
                  color: themed(0xFF777777),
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
                    color: themed(0xFF1F1F1F),
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                AppLocalizedText(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: themed(0xFF777777),
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w400,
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

class DriverSurfaceCard extends StatelessWidget {
  const DriverSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Defaults to the card surface.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? colorSurface,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x09000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class DeliveryProgress extends StatelessWidget {
  const DeliveryProgress({super.key, this.currentStep = 3});

  final int currentStep;

  static const _labels = [
    'Booked',
    'Assigned',
    'In Transit',
    'Arrived',
    'Delivered',
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(_labels.length * 2 - 1, (index) {
        if (index.isOdd) {
          final complete = index ~/ 2 < currentStep;
          return Expanded(
            child: Container(
              height: 1.5,
              color: complete ? colorsecondary : themed(0xFFD7D7D7),
            ),
          );
        }

        final step = index ~/ 2;
        final complete = step <= currentStep;
        return SizedBox(
          width: 47,
          child: Column(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: complete ? colorsecondary : colorSurface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: complete ? colorsecondary : themed(0xFFBDBDBD),
                  ),
                ),
                child: complete
                    ? const Icon(Icons.check, size: 9, color: Colors.white)
                    : null,
              ),
              const SizedBox(height: 5),
              AppLocalizedText(
                _labels[step],
                maxLines: 1,
                style: TextStyle(
                  color: complete ? themed(0xFF454545) : themed(0xFF888888),
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class DriverActionRow extends StatelessWidget {
  const DriverActionRow({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 18, color: themed(0xFF4B4B4B)),
              const SizedBox(width: 10),
              Expanded(
                child: AppLocalizedText(
                  title,
                  style: TextStyle(
                    color: themed(0xFF242424),
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              trailing ??
                  AppIcon(
                    CommonImages.Arrow_right,
                    color: themed(0xFF6D6D6D),
                    size: 20,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
