import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';
import 'trip_status_track.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../../core/utils/vehicle_type_label.dart';
import '../../../core/constants/design_metrics.dart';

/// Live status of every vehicle in a multi-truck (office) move.
Future<void> showCrewDetailsSheet(BuildContext context, TripOfferData offer) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        'crew_title'.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                      AppLocalizedText(
                        'crew_subtitle'.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  style: IconButton.styleFrom(
                    side: BorderSide(color: themed(0xFFEDEDED)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            for (final member in offer.crewMembers) ...[
              const SizedBox(height: 18),
              _CrewMember(member: member, offer: offer),
            ],
          ],
        ),
      ),
    );

/// Step reached for a crew status, matching the 5-step track.
int _step(String status) => switch (status.toLowerCase()) {
  'delivered' || 'completed' => 4,
  'arrived' || 'at_drop' || 'reached' => 3,
  'in_transit' || 'on_trip' || 'started' => 2,
  'assigned' || 'accepted' => 1,
  'booked' || 'created' => 0,
  _ => -1,
};

class _CrewMember extends StatelessWidget {
  const _CrewMember({required this.member, required this.offer});
  final Map<String, dynamic> member;
  final TripOfferData offer;

  String _text(List<String> keys, [String fallback = '']) {
    for (final key in keys) {
      final value = member[key]?.toString().trim() ?? '';
      if (value.isNotEmpty && value != 'null') return value;
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final role = _text(['roleLabel', 'role']);
    final status = _text(['tripStatus', 'status']);
    final step = _step(status);
    final small = TextStyle(
      fontSize: Fonts.sizeCaption,
      color: colorRegularSubText,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: themed(0xFFF0F3FF),
                borderRadius: BorderRadius.circular(5),
              ),
              child: AppIcon(CommonImages.User, color: colorsecondary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: AppLocalizedText(
                          _text(['fullName', 'name'], '—'),
                          translate: false,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                            color: colorregulartext,
                          ),
                        ),
                      ),
                      if (role.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: themed(0xFFE6ECFE),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: AppLocalizedText(
                            role,
                            style: TextStyle(
                              fontSize: Fonts.sizeCaption,
                              color: colorsecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  AppLocalizedText(
                    vehicleTypeLabel(
                      _text(['vehicleClass', 'vehicle'], offer.vehicleClass),
                    ),
                    translate: false,
                    style: small,
                  ),
                ],
              ),
            ),
          ],
        ),
        Divider(height: 18, color: themed(0xFFEFEFEF)),
        AppLocalizedText(
          offer.pickupAddress,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w600,
            color: colorregulartext,
          ),
        ),
        AppLocalizedText(
          offer.dropAddress,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w600,
            color: colorregulartext,
          ),
        ),
        Divider(height: 18, color: themed(0xFFEFEFEF)),
        Row(
          children: [
            Expanded(
              child: AppLocalizedText(
                _text(['orderId', 'bookingReference'], offer.orderId),
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
            ),
            if (status.isNotEmpty)
              AppLocalizedText(
                status
                    .split(RegExp(r'[_\s-]+'))
                    .map(
                      (p) =>
                          p.isEmpty ? p : p[0].toUpperCase() + p.substring(1),
                    )
                    .join(' '),
                style: TextStyle(
                  fontSize: Fonts.sizeCaption,
                  fontWeight: FontWeight.w600,
                  color: themed(0xFF2BB500),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TripStatusTrack(step: step, lastStep: 4),
        const SizedBox(height: 8),
        TripStepLabels(
          labels: const [
            'Booked',
            'Assigned',
            'In Transit',
            'Arrived',
            'Delivered',
          ],
          step: step,
        ),
      ],
    );
  }
}
