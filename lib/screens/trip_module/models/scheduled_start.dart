import '../../../core/services/scheduled_job_reminders.dart';
import 'trip_offer_data.dart';

/// When an accepted scheduled job's flow may start: from 30 minutes before
/// its pickup, never earlier, and only once the driver taps to start it.
class ScheduledStart {
  ScheduledStart._();

  static const lead = Duration(minutes: ScheduledJobReminders.headOutMinutes);

  /// This long after its pickup, a job leaves Home's next-job card.
  static const overdue = Duration(hours: 2);

  /// Words in the status of a job the driver has set off on, or finished.
  /// Any other status (accepted, assigned, driver_assigned, scheduled...)
  /// is a job still waiting to be started.
  static final _begun = RegExp(
    r'arriv|route|on_the_way|at_pickup|pickup_arrived|picked|transit|started|'
    r'on_trip|at_stop|reach|at_drop|load|otp|checklist|deliver|complet|cancel|'
    r'reject|expire|reassign',
  );

  /// The earliest the flow may start; null when the pickup time is unknown.
  /// [headOut] is accepted for callers but no longer opens the flow sooner.
  static DateTime? opensAt(DateTime? pickupAt, {DateTime? headOut}) =>
      pickupAt?.subtract(lead);

  /// False when the pickup time is unknown: it cannot be started blind.
  static bool isOpen(DateTime? pickupAt, {DateTime? headOut, DateTime? now}) {
    final opens = opensAt(pickupAt);
    return opens != null && !(now ?? DateTime.now()).isBefore(opens);
  }

  /// An accepted scheduled job still waiting to be started. It belongs to
  /// Upcoming, not to the live trip, even when the server lists it as active.
  /// [started]: trips the driver has started on this phone. An [overdue] one
  /// is no longer held back, so it can still be opened and finished.
  static bool isWaiting(
    Map<String, dynamic> data, {
    Set<String> started = const {},
    DateTime? now,
  }) {
    final offer = TripOfferData(data);
    final at = offer.scheduledAt;
    if (!offer.isScheduled || at == null) return false;
    if ((now ?? DateTime.now()).isAfter(at.add(overdue))) return false;
    final id = (data['tripId'] ?? data['id'])?.toString();
    if (started.contains(id)) return false;
    final status = (data['tripStatus'] ?? data['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    return !_begun.hasMatch(status);
  }
}
