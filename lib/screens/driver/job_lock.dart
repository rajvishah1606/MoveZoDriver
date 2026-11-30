import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/widgets/app_localized_text.dart';
import 'driver_availability.dart';

/// While a job is live, the driver can't sign out, delete the account, or
/// change the vehicle, documents or bank details the job is using. Only
/// finishing it, cancelling it or support ends a job.
abstract final class JobLock {
  /// True, after saying why, when a live job blocks the action.
  static bool blocks(BuildContext context) {
    if (!DriverAvailability.hasLiveJob(context, listen: false)) return false;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText('job_lock_blocked'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    return true;
  }
}
