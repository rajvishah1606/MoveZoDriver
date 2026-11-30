/// A trip rating from the driver.
class TripRating {
  const TripRating({
    required this.tripId,
    required this.stars,
    required this.highlights,
    this.comment = '',
    this.tip,
  });
  final String tripId;

  /// 1 to 5.
  final int stars;

  /// Keys of the selected "What did you like" chips.
  final List<String> highlights;
  final String comment;
  final num? tip;
}

/// A dispute raised on a trip.
class TripDispute {
  const TripDispute({
    required this.tripId,
    required this.reasons,
    required this.description,
    this.mediaPaths = const [],
  });
  final String tripId;

  /// Keys of the selected reasons.
  final List<String> reasons;
  final String description;
  final List<String> mediaPaths;
}

/// Sends ratings and disputes. The backend has no endpoints for these yet,
/// so [PendingTripFeedbackRepository] is used until it does.
abstract class TripFeedbackRepository {
  Future<bool> rate(TripRating rating);
  Future<bool> raiseDispute(TripDispute dispute);
}

/// Accepts submissions without sending them anywhere. Replace with an
/// API-backed implementation once rating/dispute endpoints exist.
class PendingTripFeedbackRepository implements TripFeedbackRepository {
  const PendingTripFeedbackRepository();

  @override
  Future<bool> rate(TripRating rating) async => true;

  @override
  Future<bool> raiseDispute(TripDispute dispute) async => true;
}
