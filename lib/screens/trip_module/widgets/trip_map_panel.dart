part of 'trip_components.dart';

/// The trip map. Which line it draws depends on the trip stage:
///
/// * Before pickup ([navigateToPickup]): the driver's live location → the
///   pickup, following the roads. The line is re-routed as the driver moves.
/// * In transit: the pickup ([source]) → the drop ([destination]) along the
///   roads, with the driver's live position on it when [showDriver] is set.
///
/// The road shape comes from the road router. The backend's route geometry
/// is only used when the router can't be reached, and a straight dashed
/// line only when neither is available.
class TripMapPanel extends StatefulWidget {
  const TripMapPanel({
    super.key,
    required this.distance,
    this.eta = '—',
    this.source,
    this.destination,
    this.routePoints = const [],
    this.navigateToPickup = false,
    this.showDriver = false,
    this.positions,
    this.etaBadges = false,
    this.aspectRatio = 1,
    this.onRemaining,
  });

  /// Distance left, arrival time and a Google Maps button on the map, instead
  /// of distance and travel time.
  final bool etaBadges;
  final double aspectRatio;

  /// Told when the distance still ahead changes (null while unknown).
  final ValueChanged<({double meters, bool approximate})?>? onRemaining;

  final String distance;
  final String eta;

  /// The pickup.
  final TripGeoPoint? source;

  /// The drop.
  final TripGeoPoint? destination;
  final List<TripGeoPoint> routePoints;
  final bool navigateToPickup;

  /// Show the driver's live position (always on before pickup).
  final bool showDriver;

  /// The driver's positions; the phone's GPS by default (tests pass their own).
  final Stream<Position> Function()? positions;

  /// Before pickup, the shortest time between two re-routes (the road
  /// router is rate-limited).
  @visibleForTesting
  static Duration rerouteMinInterval = const Duration(seconds: 20);

  /// Draws the map in tests instead of Google Maps (which needs the
  /// platform); gets what would be shown.
  @visibleForTesting
  static Widget Function(TripMapScene scene)? debugRenderer;

  @override
  State<TripMapPanel> createState() => _TripMapPanelState();
}
