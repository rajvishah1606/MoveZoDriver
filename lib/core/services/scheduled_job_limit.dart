import 'package:easy_localization/easy_localization.dart';

/// The most scheduled jobs a driver may hold (accepted, not yet finished or
/// cancelled) at once.
///
/// The server is the authority and enforces the same limit on accept; this
/// check only saves the driver a round trip. To change the limit, change
/// [defaultMax] or let the server send one (see [updateFromServer]).
class ScheduledJobLimit {
  ScheduledJobLimit._();

  static const defaultMax = 5;
  static int _max = defaultMax;

  static int get max => _max;

  /// Applies a limit sent by the server (e.g. `maxScheduledJobs` in an
  /// accept error or config payload); ignored unless it is a positive number.
  static void updateFromServer(Object? value) {
    final parsed = value is num ? value.toInt() : int.tryParse('$value');
    if (parsed != null && parsed > 0) _max = parsed;
  }

  /// [held]: the driver's scheduled jobs still waiting to be done. A job
  /// that completes or is cancelled leaves that list, which frees its slot.
  static bool isReached(int held) => held >= _max;

  static const _codes = {
    'SCHEDULED_JOB_LIMIT_REACHED',
    'SCHEDULED_LIMIT_REACHED',
    'MAX_SCHEDULED_JOBS_REACHED',
  };

  /// Whether a server error says the limit was hit.
  static bool isLimitError({String? errorCode, String? message}) {
    final code = errorCode?.toUpperCase() ?? '';
    return _codes.contains(code) ||
        (message ?? '').toLowerCase().contains('scheduled job limit');
  }

  static String message() =>
      'scheduled_limit_reached'.tr(namedArgs: {'max': '$_max'});
}
