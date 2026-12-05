import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/widgets/app_localized_text.dart';
import '../trip_module/provider/trip_provider.dart';
import 'package:provider/provider.dart';
import 'driver_availability.dart';

/// While a job is live, the driver can't sign out, delete the account, or
/// change the vehicle, documents or bank details the job is using. Only
/// finishing it, cancelling it or support ends a job.
abstract final class JobLock {
  /// How long [blocksAfterCheck] waits for the server.
  static const checkTimeout = Duration(seconds: 10);

  /// True, after saying why, when a live job blocks the action.
  static bool blocks(BuildContext context) {
    if (!DriverAvailability.hasLiveJob(context, listen: false)) return false;
    _say(context, 'job_lock_blocked');
    return true;
  }

  /// As [blocks], but asks the server first: after a fresh install or a
  /// failed load the phone may not know about a job yet. Also true when the
  /// server cannot be reached, so a job is never left behind unseen.
  static Future<bool> blocksAfterCheck(BuildContext context) async {
    final trips = context.read<TripProvider?>();
    if (trips == null) return blocks(context);
    final answered = await trips.checkLiveTrip().timeout(
      checkTimeout,
      onTimeout: () => false,
    );
    if (!context.mounted) return true;
    if (blocks(context)) return true;
    if (answered) return false;
    _say(context, 'job_lock_unchecked');
    return true;
  }

  static void _say(BuildContext context, String key) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(key.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
