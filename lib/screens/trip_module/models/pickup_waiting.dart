import 'trip_offer_data.dart';

enum PickupWaitPhase {
  /// The server's arrival time is not known yet.
  unknown,

  /// Before the slot: nothing is counted.
  beforeSlot,

  /// Inside the free allowance.
  free,

  /// Past the free allowance.
  billable,

  /// Counting, but the server sent no free allowance.
  counting,

  /// The server ended the wait: nothing counts any more.
  stopped,
}

/// A trip's pickup wait, from the server's `pickupWaiting` clock. It starts at
/// the recorded arrival, or for a Scheduled trip at the later of that and the
/// slot. The app only counts time between refreshes; it never works out a
/// charge.
class PickupWaiting {
  const PickupWaiting({
    this.startsAt,
    this.chargeableAt,
    this.slot,
    this.state = '',
    this.freeMinutes,
    this.chargeableElapsedSeconds,
    this.estimatedChargePaise,
    this.ratePerMinutePaise,
  });

  final DateTime? startsAt;
  final DateTime? chargeableAt;

  /// The Scheduled slot; null for an instant trip.
  final DateTime? slot;

  /// `not_arrived`, `scheduled`, `free_wait`, `chargeable_wait` or `stopped`.
  final String state;
  final num? freeMinutes;
  final num? chargeableElapsedSeconds;
  final num? estimatedChargePaise;
  final num? ratePerMinutePaise;

  factory PickupWaiting.of(TripOfferData offer) {
    final value = offer.raw['pickupWaiting'];
    final clock = value is Map ? value : const {};
    DateTime? time(String key) =>
        DateTime.tryParse('${clock[key] ?? ''}')?.toLocal();
    num? number(String key) => num.tryParse('${clock[key] ?? ''}');

    final slot = offer.isScheduled ? offer.scheduledAt : null;
    var startsAt = time('startsAt');
    // No clock sent: the same rule, from the server's arrival time.
    final arrived = offer.pickupArrivedAt;
    if (startsAt == null && arrived != null) {
      startsAt = slot != null && slot.isAfter(arrived) ? slot : arrived;
    }
    var chargeableAt = time('chargeableAt') ?? time('freeUntil');
    final freeMinutes = number('freeMinutes');
    if (chargeableAt == null && startsAt != null && freeMinutes != null) {
      chargeableAt = startsAt.add(Duration(minutes: freeMinutes.toInt()));
    }
    return PickupWaiting(
      startsAt: startsAt,
      chargeableAt: chargeableAt,
      slot: slot,
      state: '${clock['state'] ?? ''}',
      freeMinutes: freeMinutes,
      chargeableElapsedSeconds: number('chargeableElapsedSeconds'),
      estimatedChargePaise: number('estimatedChargePaise'),
      ratePerMinutePaise: number('ratePerMinutePaise'),
    );
  }

  /// The phase at [now], and the time to show for it: until the start, left of
  /// the free wait, or spent waiting past it. A stopped wait keeps the
  /// server's billable time.
  ({PickupWaitPhase phase, Duration time}) at(DateTime now) {
    if (state == 'stopped') {
      return (
        phase: PickupWaitPhase.stopped,
        time: Duration(seconds: chargeableElapsedSeconds?.toInt() ?? 0),
      );
    }
    final start = startsAt ?? (slot?.isAfter(now) == true ? slot : null);
    if (start == null) {
      return (phase: PickupWaitPhase.unknown, time: Duration.zero);
    }
    if (now.isBefore(start)) {
      return (phase: PickupWaitPhase.beforeSlot, time: start.difference(now));
    }
    final end = chargeableAt;
    if (end == null) {
      return (phase: PickupWaitPhase.counting, time: now.difference(start));
    }
    return now.isBefore(end)
        ? (phase: PickupWaitPhase.free, time: end.difference(now))
        : (phase: PickupWaitPhase.billable, time: now.difference(end));
  }
}
