import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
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
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 4),
        AppLocalizedText(
          hint.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular + 1,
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
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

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
      borderRadius: BorderRadius.circular(5),
      side: BorderSide(
        color: selected ? colorsecondary : colorAppBarButtonBorder,
        width: selected ? 1.6 : 1,
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            if (icon != null) ...[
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
                  fontSize: Fonts.sizeBold + 1,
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
      borderRadius: BorderRadius.circular(5),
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
              fontSize: Fonts.sizeRegular + 0.5,
              fontWeight: FontWeight.w600,
              color: colorregulartext,
            ),
          ),
        ),
      ],
    ),
  );
}
