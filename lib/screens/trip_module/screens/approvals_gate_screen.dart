import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';
import '../../../core/constants/design_metrics.dart';

/// One office-shifting approval (COI, freight lift, security…).
class TripApproval {
  const TripApproval({
    required this.title,
    required this.description,
    required this.status,
  });
  final String title;
  final String description;

  /// Lower-case: verified, pending, rejected…
  final String status;

  bool get verified => status == 'verified' || status == 'approved';

  /// The checklist designed for office shifting, shown as pending when the
  /// trip carries no approvals yet.
  static const defaults = [
    TripApproval(
      title: 'approval_internal',
      description: 'approval_internal_body',
      status: 'pending',
    ),
    TripApproval(
      title: 'approval_pickup_coi',
      description: 'approval_pickup_coi_body',
      status: 'pending',
    ),
    TripApproval(
      title: 'approval_drop_coi',
      description: 'approval_drop_coi_body',
      status: 'pending',
    ),
    TripApproval(
      title: 'approval_freight_lift',
      description: 'approval_freight_lift_body',
      status: 'pending',
    ),
    TripApproval(
      title: 'approval_security',
      description: 'approval_security_body',
      status: 'pending',
    ),
    TripApproval(
      title: 'approval_data_waiver',
      description: 'approval_data_waiver_body',
      status: 'pending',
    ),
  ];

  /// Approvals from the trip (`approvals` list), else [defaults].
  static List<TripApproval> fromOffer(TripOfferData offer) {
    final value = offer.raw['approvals'] ?? offer.shipment['approvals'];
    if (value is! List || value.isEmpty) return defaults;
    return [
      for (final item in value.whereType<Map>())
        TripApproval(
          title: '${item['title'] ?? item['name'] ?? item['type'] ?? ''}',
          description: '${item['description'] ?? item['note'] ?? ''}',
          status: '${item['status'] ?? 'pending'}'.toLowerCase(),
        ),
    ];
  }
}

/// Approval checklist the customer completes for an office move.
class ApprovalsGateScreen extends StatelessWidget {
  const ApprovalsGateScreen({super.key, required this.offerData});
  final Map<String, dynamic> offerData;

  @override
  Widget build(BuildContext context) {
    final approvals = TripApproval.fromOffer(TripOfferData(offerData));
    final done = approvals.where((a) => a.verified).length;
    final complete = done == approvals.length;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'approval_title',
        subtitle: 'approval_subtitle',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(25, 20, 25, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: AppLocalizedText(
                  'approval_checklist'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular + 1,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ),
              _Pill(
                text: 'approval_progress'.tr(
                  args: ['$done', '${approvals.length}'],
                ),
                verified: complete,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: colorSurface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                for (final (i, approval) in approvals.indexed) ...[
                  if (i > 0) Divider(height: 1, color: themed(0xFFEFEFEF)),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppLocalizedText(
                                approval.title.tr(),
                                style: TextStyle(
                                  fontSize: Fonts.sizeRegular,
                                  fontWeight: FontWeight.w600,
                                  color: colorregulartext,
                                ),
                              ),
                              if (approval.description.isNotEmpty)
                                AppLocalizedText(
                                  approval.description.tr(),
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular - 1.5,
                                    color: colorRegularSubText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _Pill(
                          text:
                              (approval.verified
                                      ? 'approval_verified'
                                      : 'approval_pending')
                                  .tr(),
                          verified: approval.verified,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.verified});
  final String text;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final color = verified ? themed(0xFF2BB500) : themed(0xFFE08A00);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      child: AppLocalizedText(
        text,
        translate: false,
        style: TextStyle(
          fontSize: Fonts.sizeRegular - 1,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// "Approvals Gate · Review" tile shown on office-shifting trips.
class TripApprovalsTile extends StatelessWidget {
  const TripApprovalsTile({super.key, required this.offerData});
  final Map<String, dynamic> offerData;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: themed(0xFFF0F3FF),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            Icons.fact_check_outlined,
            size: 17,
            color: colorsecondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'approval_title'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w600,
                  color: colorregulartext,
                ),
              ),
              AppLocalizedText(
                'approval_subtitle'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular - 2,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ApprovalsGateScreen(offerData: offerData),
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: colorsecondary,
            minimumSize: const Size(0, 28),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
            ),
          ),
          child: AppLocalizedText(
            'approval_review'.tr(),
            style: const TextStyle(
              fontSize: Fonts.sizeRegular - 1,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ],
    ),
  );
}
