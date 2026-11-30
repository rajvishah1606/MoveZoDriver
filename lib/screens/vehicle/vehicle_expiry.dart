import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/constants/color_constant.dart';
import '../../core/constants/common_font.dart';
import '../../core/widgets/app_localized_text.dart';

/// A vehicle document with an expiry date.
enum VehicleDocument {
  insurance('insuranceExpiryDate', 'vehicle_doc_insurance'),
  permit('permitExpiryDate', 'vehicle_doc_permit'),
  puc('pucExpiryDate', 'vehicle_doc_puc');

  const VehicleDocument(this.field, this.labelKey);

  /// The vehicle's expiry field in the API.
  final String field;
  final String labelKey;
}

/// Where a vehicle stands on its document expiry rules.
enum VehicleExpiryState {
  /// Nothing expires within 30 days.
  active,

  /// A document expires within 30 days (reminders at 30 / 7 / 1 days).
  expiring,

  /// A document has expired: inactive for new jobs (a current job can
  /// finish) until the renewed document is approved.
  expired,

  /// A renewed document was uploaded and is being reviewed.
  underReview,

  /// Switched off for another reason.
  inactive,
}

/// The expiry rule result for one vehicle.
class VehicleExpiry {
  const VehicleExpiry(
    this.state, {
    this.document,
    this.expiresOn,
    this.daysLeft,
  });

  final VehicleExpiryState state;

  /// The document that decides [state] (soonest or longest expired).
  final VehicleDocument? document;
  final DateTime? expiresOn;

  /// Days until [expiresOn] (0 = today, negative = expired).
  final int? daysLeft;

  /// Reminder days before an expiry.
  static const reminderDays = [30, 7, 1];

  static const _reviewStates = {
    'under_review',
    'in_review',
    'pending',
    'pending_review',
    'pending_verification',
    'submitted',
    'reverification',
  };

  /// The expiry date of [document] on [vehicle], or null.
  static DateTime? expiryOf(Map<String, dynamic> vehicle, VehicleDocument d) {
    final date = DateTime.tryParse(vehicle[d.field]?.toString() ?? '');
    return date == null ? null : DateUtils.dateOnly(date.toLocal());
  }

  /// Applies the rules to [vehicle] (an item of GET /vehicles).
  factory VehicleExpiry.of(Map<String, dynamic> vehicle, {DateTime? now}) {
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    final status =
        [
              vehicle['verificationStatus'],
              vehicle['documentStatus'],
              vehicle['reviewStatus'],
              vehicle['status'],
            ]
            .map((value) => value?.toString().toLowerCase() ?? '')
            .firstWhere((value) => value.isNotEmpty, orElse: () => '');
    // A re-upload returns the vehicle to review, whatever the old dates say.
    if (_reviewStates.contains(status)) {
      return const VehicleExpiry(VehicleExpiryState.underReview);
    }
    VehicleExpiry? soonest;
    for (final document in VehicleDocument.values) {
      final date = expiryOf(vehicle, document);
      if (date == null) continue;
      final days = date.difference(today).inDays;
      if (soonest == null || days < soonest.daysLeft!) {
        soonest = VehicleExpiry(
          days < 0
              ? VehicleExpiryState.expired
              : days <= reminderDays.first
              ? VehicleExpiryState.expiring
              : VehicleExpiryState.active,
          document: document,
          expiresOn: date,
          daysLeft: days,
        );
      }
    }
    if (soonest != null && soonest.state != VehicleExpiryState.active) {
      return soonest;
    }
    if (vehicle['isActive'] == false) {
      return const VehicleExpiry(VehicleExpiryState.inactive);
    }
    return const VehicleExpiry(VehicleExpiryState.active);
  }

  /// The most urgent of [vehicles] (for the Vehicle Details row):
  /// expired, then the soonest expiry, then under review.
  static VehicleExpiry? mostUrgent(
    Iterable<Map<String, dynamic>> vehicles, {
    DateTime? now,
  }) {
    VehicleExpiry? worst;
    int rank(VehicleExpiry e) => switch (e.state) {
      VehicleExpiryState.expired => 0,
      VehicleExpiryState.expiring => 1,
      VehicleExpiryState.underReview => 2,
      VehicleExpiryState.inactive => 3,
      VehicleExpiryState.active => 4,
    };
    for (final vehicle in vehicles) {
      final expiry = VehicleExpiry.of(vehicle, now: now);
      if (expiry.state == VehicleExpiryState.active) continue;
      if (worst == null ||
          rank(expiry) < rank(worst) ||
          (rank(expiry) == rank(worst) &&
              (expiry.daysLeft ?? 0) < (worst.daysLeft ?? 0))) {
        worst = expiry;
      }
    }
    return worst;
  }

  /// "Insurance expires in 7 days", "Inactive · PUC expired", …
  String get label {
    final name = document?.labelKey.tr() ?? '';
    return switch (state) {
      VehicleExpiryState.expired => 'vehicle_inactive_expired'.tr(args: [name]),
      VehicleExpiryState.expiring => switch (daysLeft) {
        0 => 'vehicle_expires_today'.tr(args: [name]),
        1 => 'vehicle_expires_tomorrow'.tr(args: [name]),
        _ => 'vehicle_expires_in_days'.tr(args: [name, '$daysLeft']),
      },
      VehicleExpiryState.underReview => 'vehicle_under_review'.tr(),
      VehicleExpiryState.inactive => 'vehicle_inactive'.tr(),
      VehicleExpiryState.active => '',
    };
  }

  /// Chip colours: red expired, orange within 7 days, amber within 30,
  /// blue under review, grey inactive.
  Color get color => switch (state) {
    VehicleExpiryState.expired => themed(0xFFD32F2F),
    VehicleExpiryState.expiring =>
      (daysLeft ?? 30) <= 7 ? themed(0xFFE8710A) : themed(0xFFB7791F),
    VehicleExpiryState.underReview => colorsecondary,
    VehicleExpiryState.inactive || VehicleExpiryState.active => colorDarkGrey,
  };
}

/// The expiry chip on a vehicle row (nothing when all is well).
class VehicleExpiryChip extends StatelessWidget {
  const VehicleExpiryChip(this.expiry, {super.key});
  final VehicleExpiry expiry;

  @override
  Widget build(BuildContext context) {
    if (expiry.state == VehicleExpiryState.active) {
      return const SizedBox.shrink();
    }
    final color = expiry.color;
    return Container(
      key: ValueKey('vehicle-expiry-${expiry.state.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (expiry.state) {
              VehicleExpiryState.expired => Icons.block_rounded,
              VehicleExpiryState.underReview => Icons.hourglass_top_rounded,
              _ => Icons.schedule_rounded,
            },
            size: 12,
            color: color,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: AppLocalizedText(
              expiry.label,
              translate: false,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 0.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
