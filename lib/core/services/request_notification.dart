import '../../screens/trip_module/models/trip_offer_data.dart';
import '../constants/api_endpoints.dart';
import 'api_service.dart';
import 'head_out.dart';
import 'push_notification_payload.dart';
import 'shared_preferences.dart';

/// The text of a new-request notification: what the request screen shows.
/// It can be read on the lock screen, and the customer (name, rating) is not
/// shown before the driver accepts.
///
/// In English: notifications are also built while the app is closed, where
/// the translations aren't loaded.
class RequestNotificationContent {
  const RequestNotificationContent({
    required this.title,
    required this.summary,
    required this.details,
    this.expiresAt,
    this.isBid = false,
    this.overlay = const {},
  });

  /// What the popup over other apps shows (plain values, so it can be sent
  /// to the overlay): no customer details.
  final Map<String, Object?> overlay;

  /// A bid request: the driver enters an amount rather than accepting.
  final bool isBid;

  /// "New Ride Request • ₹450".
  final String title;

  /// The collapsed line: "Indiranagar → Whitefield • 12 km".
  final String summary;

  /// The expanded text, one fact per line.
  final String details;

  /// When the driver can no longer answer; null if the server doesn't say.
  final DateTime? expiresAt;

  /// Time left to answer at [now]; null without an expiry.
  Duration? remaining(DateTime now) => expiresAt?.difference(now);

  /// Whether it is known to be too late.
  bool hasEnded(DateTime now) {
    final left = remaining(now);
    return left != null && left <= Duration.zero;
  }

  /// Null when [data] says too little about the job (no pickup or drop).
  static RequestNotificationContent? fromOffer(
    Map<String, dynamic> data, {
    DateTime? now,
  }) {
    final offer = TripOfferData(data);
    bool known(String value) => value.trim().isNotEmpty && value != '—';
    String join(Iterable<String> parts) => parts.where(known).join(' • ');

    final pickup = offer.pickupPlace;
    final drop = offer.dropPlace;
    if (!known(pickup) && !known(drop)) return null;

    final fare = offer.fare;
    final type = switch (offer.flowType) {
      TripFlowType.scheduled => 'Schedule',
      TripFlowType.officeShifting => 'Office Shifting',
      TripFlowType.instant => 'Instant',
    };
    final distance = offer.tripLegKm == null
        ? offer.tripDistance
        : TripOfferData.kmLabel(offer.tripLegKm!);
    final toPickup = offer.pickupLegKm;
    final loaders = offer.loaderCount;
    final pickupTime = offer.pickupTimeLabel;
    // Pickup, drop and distance first: a banner shows the top lines.
    final lines = [
      if (known(pickup))
        'Pickup: ${known(offer.pickupAddress) ? offer.pickupAddress : pickup}',
      if (known(drop))
        'Drop-off: ${known(offer.dropAddress) ? offer.dropAddress : drop}',
      join([
        if (known(distance)) 'Distance: $distance',
        if (toPickup != null) '${TripOfferData.kmLabel(toPickup)} to pickup',
      ]),
      join([
        offer.orderId,
        if (offer.vehicleClass != '—') offer.vehicleType,
        offer.vehicleCapacity,
        'Shipment Type $type',
      ]),
      join([
        offer.paymentMethod,
        if (loaders > 0) '$loaders Loader${loaders == 1 ? '' : 's'}',
      ]),
      if (known(pickupTime)) 'Pick-Up Time: $pickupTime',
    ];
    return RequestNotificationContent(
      title: [
        offer.flowType == TripFlowType.instant
            ? 'New Ride Request'
            : offer.requestTitle,
        if (known(fare)) '₹$fare',
      ].join(' • '),
      summary: join([
        [pickup, drop].where(known).join(' → '),
        distance,
      ]),
      isBid: offer.isBidRequest,
      overlay: {
        'loadId': offer.loadId,
        'orderId': known(offer.orderId) ? offer.orderId : '',
        'fare': known(fare) ? fare : '',
        'pickup': known(pickup) ? pickup : '',
        'drop': known(drop) ? drop : '',
        'distance': known(distance) ? distance : '',
        'vehicle': offer.vehicleClass != '—' ? offer.vehicleType : '',
        'capacity': known(offer.vehicleCapacity) ? offer.vehicleCapacity : '',
        'type': type,
        'payment': known(offer.paymentMethod) ? offer.paymentMethod : '',
        'loaders': loaders,
        'pickupTime': known(pickupTime) ? pickupTime : '',
        'isBid': offer.isBidRequest,
        'expiresAt': _answerBy(
          offer,
          now ?? DateTime.now(),
        )?.millisecondsSinceEpoch,
      },
      details: lines.where((line) => line.isNotEmpty).join('\n'),
      expiresAt: _answerBy(offer, now ?? DateTime.now()),
    );
  }

  /// The server's expiry, cut to the new request's short window.
  static DateTime? _answerBy(TripOfferData offer, DateTime now) {
    final sent = _expiryOf(offer.raw, now);
    if (!offer.hasShortResponseWindow) return sent;
    final latest = now.add(
      const Duration(seconds: TripOfferData.newRequestResponseSeconds),
    );
    return sent == null || sent.isAfter(latest) ? latest : sent;
  }

  /// `expiresAt` (a time), else `offer.remainingSeconds`.
  static DateTime? _expiryOf(Map<String, dynamic> raw, DateTime now) {
    final offer = raw['offer'] is Map ? raw['offer'] as Map : const {};
    final value = '${offer['expiresAt'] ?? raw['expiresAt'] ?? ''}';
    final at = DateTime.tryParse(value);
    if (at != null) return at.toLocal();
    final seconds = int.tryParse('${offer['remainingSeconds'] ?? ''}');
    return seconds == null ? null : now.add(Duration(seconds: seconds));
  }
}

/// What to show for a new request pushed while the app is closed or in the
/// background, or null to show nothing: signed out, suspended, or the
/// request is already gone.
///
/// The push carries little, so the whole offer is fetched; without it (no
/// network) whatever the push itself says is used.
Future<({RequestNotificationContent? content})?> prepareRequestNotification(
  Map<String, dynamic> push, {
  ApiService? apiService,
  DateTime? now,
}) async {
  // The app may have changed these since this isolate read them.
  await AppPreferences.reload();
  final token = await AppPreferences.getAccessToken();
  if (token == null || token.isEmpty) {
    return null;
  }
  final current = now ?? DateTime.now();
  final suspended = await AppPreferences.getDriverSuspendedUntil();
  if (suspended != null && suspended.isAfter(current)) {
    return null;
  }
  if (await AppPreferences.getStopAfterJob()) {
    return null;
  }
  if (await AppPreferences.getAwaitingVehicle()) {
    return null;
  }
  if (await HeadOut.isPausedInStorage(current)) {
    return null;
  }

  var data = PushNotificationPayload.normalize(push);
  final loadId = PushNotificationPayload.extractLoadId(data);
  if (loadId.isNotEmpty) {
    try {
      // getOptional: an expired token here must not sign the driver out from
      // the background.
      final response = await (apiService ?? ApiService())
          .getOptional(ApiEndpoints.loadOffer(loadId))
          .timeout(const Duration(seconds: 8));
      final offer = response is Map ? response['data'] : null;
      if (offer is Map) {
        data = TripOfferData.mergeData(data, Map<String, dynamic>.from(offer));
      }
    } on ApiException catch (error) {
      // Taken, expired or cancelled: nothing to answer.
      if (const {404, 409, 410}.contains(error.statusCode)) return null;
    } catch (_) {
      // No connection or too slow: use the push alone.
    }
  }
  final content = RequestNotificationContent.fromOffer(data, now: current);
  if (content != null && content.hasEnded(current)) return null;
  return (content: content);
}
