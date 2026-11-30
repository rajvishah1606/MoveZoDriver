part of 'trip_components.dart';

/// Waiting time at the pickup: counts up from when the driver marked
/// arrival ([arrivedAt]). Shown only after arrival (Pickup OTP screen).
/// With a [tripId] it also has the Start / Stop waiting timer.
class PickupWaitingCard extends StatefulWidget {
  const PickupWaitingCard({
    super.key,
    required this.arrivedAt,
    this.tripId,
    this.detentionReason = 'Waiting at pickup',
  });

  /// Null when the arrival time is unknown: shows —.
  final DateTime? arrivedAt;

  /// Enables the waiting (detention) timer controls.
  final String? tripId;
  final String detentionReason;

  @override
  State<PickupWaitingCard> createState() => _PickupWaitingCardState();
}
