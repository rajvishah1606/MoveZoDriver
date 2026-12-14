import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/widgets/app_localized_text.dart';

/// A section heading with its hint, as in the Add Vehicle flow.
class VehicleFlowTitle extends StatelessWidget {
  const VehicleFlowTitle(this.title, this.hint, {super.key});

  /// Translation keys.
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppLocalizedText(
          title.tr(),
          style: TextStyle(
            fontFamily: Fonts.satoshiBold,
            fontSize: Fonts.sizeHeading,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 4),
        AppLocalizedText(
          hint.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
      ],
    ),
  );
}

/// A selectable card (type, sub-type, body, fuel). Without [onTap] it is
/// locked: the selected card stays highlighted, the others are dimmed.
class VehicleOptionCard extends StatelessWidget {
  const VehicleOptionCard({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.image,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  /// An asset picture of the vehicle, shown instead of [icon].
  final String? image;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Opacity(
      opacity: onTap == null && !selected ? 0.45 : 1,
      child: _card(),
    ),
  );

  Widget _card() => Material(
    color: selected ? colorsecondary.withValues(alpha: 0.08) : colorSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: selected ? colorsecondary : colorAppBarButtonBorder,
        width: selected ? 1.6 : 1,
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: image != null ? 8 : 14,
        ),
        child: Row(
          children: [
            if (image != null) ...[
              Image.asset(
                image!,
                width: 64,
                height: 48,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Icon(icon ?? Icons.directions_car_outlined),
              ),
              const SizedBox(width: 12),
            ] else if (icon != null) ...[
              Icon(
                icon,
                color: selected ? colorsecondary : colorRegularSubText,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: AppLocalizedText(
                label,
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w600,
                  color: colorregulartext,
                ),
              ),
            ),
            Icon(
              onTap == null && selected
                  ? Icons.lock_rounded
                  : selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? colorsecondary : colorRegularSubText,
            ),
          ],
        ),
      ),
    ),
  );
}

/// A tinted note with an icon (RC manual check, fuel mismatch).
class VehicleFlowNote extends StatelessWidget {
  const VehicleFlowNote({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;

  /// Already translated.
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: AppLocalizedText(
            text,
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w600,
              color: colorregulartext,
            ),
          ),
        ),
      ],
    ),
  );
}

/// The step bar: one rounded segment per step, filled up to the current one.
class VehicleStepBar extends StatelessWidget {
  const VehicleStepBar({super.key, required this.step, required this.total});

  /// The current step, 1-based.
  final int step;
  final int total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
    child: Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          if (i > 1) const SizedBox(width: 4),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 4,
              decoration: BoxDecoration(
                color: i <= step ? colorsecondary : colorAppBarButtonBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// An Indian number plate showing what is typed, for the first step.
class VehiclePlatePreview extends StatelessWidget {
  const VehiclePlatePreview({super.key, required this.number});

  /// The registration number, e.g. GJ01AB1234; empty shows a sample.
  final String number;

  /// GJ01AB1234 -> GJ 01 AB 1234.
  static String spaced(String value) {
    final match = RegExp(
      r'^([A-Z]{2})(\d{1,2})([A-Z]{0,3})(\d{0,4})$',
    ).firstMatch(value);
    if (match == null) return value;
    return [
      for (var i = 1; i <= 4; i++)
        if (match.group(i)!.isNotEmpty) match.group(i)!,
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final text = number.isEmpty ? 'GJ 01 AB 1234' : spaced(number);
    const ink = Color(0xFF1B1B1B);
    return Column(
      children: [
        const SizedBox(height: 4),
        // The kinds of vehicle that can be added.
        Row(
          key: const ValueKey('add-vehicle-illustration'),
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final image in [
              CommonImages.bike,
              CommonImages.scooter,
              CommonImages.threeWheeler,
              CommonImages.truck,
            ])
              Image.asset(
                image,
                height: 56,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox(height: 56),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          key: const ValueKey('add-vehicle-plate'),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ink, width: 2),
          ),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 30,
                  alignment: Alignment.center,
                  color: const Color(0xFF1E4DB7),
                  child: const Text(
                    'IND',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: Fonts.sizeCaption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: Fonts.sizeDisplay,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: number.isEmpty ? const Color(0xFFB0B0B0) : ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
      ],
    );
  }
}
