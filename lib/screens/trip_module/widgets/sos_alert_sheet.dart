import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';

/// What the driver can say is wrong: the categories `POST /trips/{id}/sos`
/// accepts.
const sosCategories = ['accident', 'medical', 'safety', 'breakdown', 'other'];

const sosEmergencyNumber = '112';

/// "Send an SOS alert?": the driver says what is wrong first, so a pocket tap
/// never raises an alert. Returns the category to send, or null when nothing
/// is sent.
Future<String?> showSosAlertSheet(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const SosAlertSheet(),
    );

class SosAlertSheet extends StatefulWidget {
  const SosAlertSheet({super.key});

  @override
  State<SosAlertSheet> createState() => _SosAlertSheetState();
}

class _SosAlertSheetState extends State<SosAlertSheet> {
  String? _category;

  Color get _red => themed(0xFFDC2626);

  /// Opens the phone's dialer with 112; the driver presses call there.
  Future<void> _callEmergency() async {
    final messenger = ScaffoldMessenger.of(context);
    final launched = await launchUrl(
      Uri(scheme: 'tel', path: sosEmergencyNumber),
    );
    if (!launched) {
      messenger.showSnackBar(
        SnackBar(content: AppLocalizedText('sos_unavailable'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
      child: Column(
        key: const ValueKey('sos-alert-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(
            'sos_confirm_title'.tr(),
            translate: false,
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 4),
          AppLocalizedText(
            'sos_confirm_body'.tr(),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorRegularSubText,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in sosCategories)
                _Chip(
                  key: ValueKey('sos-category-$category'),
                  label: 'sos_category_$category'.tr(),
                  selected: _category == category,
                  color: _red,
                  onTap: () => setState(() => _category = category),
                ),
            ],
          ),
          const SizedBox(height: 22),
          // Call 112: the standard outlined button.
          SizedBox(
            height: DesignMetrics.controlHeight,
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const ValueKey('sos-call-112'),
              onPressed: _callEmergency,
              style: OutlinedButton.styleFrom(
                foregroundColor: colorregulartext,
                side: BorderSide(color: colorsecondary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignMetrics.buttonRadius,
                  ),
                ),
              ),
              icon: const Icon(Icons.call, size: 18),
              label: AppLocalizedText(
                'sos_call_112'.tr(),
                translate: false,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Send alert: the standard button, grey until a reason is chosen.
          MovezoPrimaryButton(
            key: const ValueKey('sos-send'),
            label: 'sos_send'.tr(),
            icon: null,
            onPressed: _category == null
                ? null
                : () => Navigator.pop(context, _category),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              key: const ValueKey('sos-dont-send'),
              onPressed: () => Navigator.pop(context),
              child: AppLocalizedText(
                'sos_dont_send'.tr(),
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorsecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(5),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: selected ? color.withValues(alpha: 0.08) : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: selected ? color : themed(0xFFD9DCE3)),
      ),
      child: AppLocalizedText(
        label,
        translate: false,
        style: TextStyle(
          fontSize: Fonts.sizeRegular,
          color: selected ? color : colorregulartext,
        ),
      ),
    ),
  );
}
