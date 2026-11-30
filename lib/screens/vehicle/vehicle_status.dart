import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/constants/color_constant.dart';
import '../../core/constants/common_font.dart';
import '../../core/widgets/app_localized_text.dart';

/// A vehicle's verification, from the API's flags, e.g.
/// `{"rcVerified": true, "rcVerificationStatus": "verified"}`.
enum VehicleStatus {
  verified,
  pending,
  rejected;

  static const _verifiedStates = {'verified', 'approved', 'active', 'success'};
  static const _rejectedStates = {'rejected', 'failed', 'declined', 'invalid'};

  /// Verified only when every status the vehicle carries says so; any
  /// rejected one wins; otherwise (or with none) it is pending.
  static VehicleStatus of(Map<String, dynamic> vehicle) {
    final states = <bool?>[];
    for (final key in const ['rcVerified', 'isVerified', 'verified']) {
      final value = vehicle[key]?.toString().trim().toLowerCase();
      if (value == 'true') states.add(true);
      if (value == 'false') states.add(null);
    }
    for (final key in const [
      'rcVerificationStatus',
      'verificationStatus',
      'status',
    ]) {
      final value = vehicle[key]?.toString().trim().toLowerCase() ?? '';
      if (value.isEmpty) continue;
      states.add(
        _verifiedStates.contains(value)
            ? true
            : _rejectedStates.contains(value)
            ? false
            : null,
      );
    }
    if (states.contains(false)) return rejected;
    if (states.isNotEmpty && states.every((state) => state == true)) {
      return verified;
    }
    return pending;
  }

  /// Short label, e.g. on the vehicle list.
  String get labelKey => 'vehicle_status_$name';

  Color get color => switch (this) {
    verified => colorStatusGreen,
    pending => colorStatusAmber,
    rejected => themed(0xFFC62828),
  };

  IconData get icon => switch (this) {
    verified => Icons.verified_rounded,
    pending => Icons.hourglass_top_rounded,
    rejected => Icons.error_outline_rounded,
  };
}

class VehicleStatusChip extends StatelessWidget {
  const VehicleStatusChip(this.status, {super.key});
  final VehicleStatus status;

  @override
  Widget build(BuildContext context) {
    final color = status.color;
    return Container(
      key: ValueKey('vehicle-status-${status.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 12, color: color),
          const SizedBox(width: 3),
          AppLocalizedText(
            status.labelKey.tr(),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular - 0.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
