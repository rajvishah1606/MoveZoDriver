part of 'trip_components.dart';

/// A trip's summary on the Payment and Order Details screens: who it was for,
/// the pickup and drop route (as on the other trip screens), the trip distance
/// and the total time. No progress line or contact actions.
class PaymentTripCard extends StatefulWidget {
  const PaymentTripCard({
    super.key,
    required this.offer,
    this.reference,
    this.status,
    this.statusColor,
  });
  final TripOfferData offer;

  /// The booking reference; the trip's order id by default.
  final String? reference;

  /// A status chip under the reference (Order Details only).
  final String? status;
  final Color? statusColor;

  @override
  State<PaymentTripCard> createState() => _PaymentTripCardState();
}

class _PaymentTripCardState extends State<PaymentTripCard> {
  /// Pickup → drop by road, used when the trip carries no trip distance.
  double? _roadKm;
  bool _loading = false;

  /// The server's own pickup → drop distance.
  double? get _givenKm => _number(
    widget.offer.route['tripDistanceKm'] ?? widget.offer.raw['tripDistanceKm'],
  );

  static double? _number(dynamic value) =>
      double.tryParse(value?.toString().trim() ?? '');

  @override
  void initState() {
    super.initState();
    if (_givenKm == null) unawaited(_loadRoadDistance());
  }

  Future<void> _loadRoadDistance() async {
    final pickup = widget.offer.pickupPoint;
    final drop = widget.offer.dropPoint;
    if (pickup == null || drop == null) return;
    _loading = true;
    RoadRouteResult? result;
    try {
      result = await RoadRouteService.route(
        source: LatLng(pickup.latitude, pickup.longitude),
        destination: LatLng(drop.latitude, drop.longitude),
      );
    } catch (_) {
      result = null;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      final meters = result?.distanceMeters ?? 0;
      if (meters > 0) _roadKm = meters / 1000;
    });
  }

  /// The trip distance, and whether it is only a straight-line approximation.
  ({double? km, bool approximate}) get _distance {
    final known = _givenKm ?? _roadKm;
    if (known != null) return (km: known, approximate: false);
    if (_loading) return (km: null, approximate: false);
    final other = widget.offer.tripLegKm;
    if (other != null) return (km: other, approximate: false);
    final pickup = widget.offer.pickupPoint;
    final drop = widget.offer.dropPoint;
    if (pickup == null || drop == null) return (km: null, approximate: false);
    return (km: TripOfferData.straightLineKm(pickup, drop), approximate: true);
  }

  /// How long the delivered trip took (from acceptance, else its start, to
  /// completion). Before it is completed: the server's trip duration, else
  /// estimated from the distance at the same truck speed as the New Request
  /// screen. A delivered trip without its times shows none, not an estimate.
  int? _minutes(double? km) {
    final offer = widget.offer;
    final started = offer.acceptedAt ?? offer.startedAt;
    final completed = offer.completedAt;
    if (completed != null) {
      // The server counts from the trip's start, as the customer sees it.
      final server = offer.serverDurationMinutes;
      if (server != null) return server;
      return started != null && completed.isAfter(started)
          ? (completed.difference(started).inSeconds / 60).ceil()
          : null;
    }
    final given = _number(
      offer.route['tripDurationMinutes'] ??
          offer.route['durationMinutes'] ??
          offer.raw['tripDurationMinutes'],
    );
    if (given != null) return given.round();
    if (km == null) return null;
    return (km * 60 / TripOfferData.averageSpeedKmh).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final regular = TextStyle(
      fontFamily: Fonts.satoshiRegular,
      fontSize: Fonts.sizeRegular,
      height: 1.3,
      color: colorRegularSubText,
    );
    final bold = TextStyle(
      fontFamily: Fonts.satoshiBold,
      fontSize: Fonts.sizeBold,
      height: 1.3,
      fontWeight: FontWeight.w700,
      color: colorregulartext,
    );
    final (:km, :approximate) = _distance;
    final minutes = _minutes(km);
    final prefix = approximate ? '≈ ' : '';
    // A time measured from the trip's timestamps is not approximate.
    final timed = offer.completedAt != null;

    Widget metric(String label, String value, {bool end = false}) => Expanded(
      child: Column(
        crossAxisAlignment: end
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          AppLocalizedText(
            label,
            style: regular,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          AppLocalizedText(
            value,
            translate: false,
            style: bold.copyWith(color: colorsecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );

    return Container(
      key: const ValueKey('payment-trip-card'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: offer.customerImage.isEmpty
                      ? AppIcon(CommonImages.User, color: colorsecondary)
                      : Image.network(
                          offer.customerImage,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              AppIcon(CommonImages.User, color: colorsecondary),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      offer.customerName,
                      translate: false,
                      style: bold.copyWith(fontSize: Fonts.sizeRegular),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    AppLocalizedText(
                      [
                        offer.vehicleType,
                        if (offer.vehicleCapacity.isNotEmpty)
                          offer.vehicleCapacity,
                      ].join(' • '),
                      style: regular,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppLocalizedText(
                    widget.reference ?? offer.orderId,
                    translate: false,
                    style: bold,
                  ),
                  if (widget.status case final status?) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (widget.statusColor ?? colorsecondary)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: AppLocalizedText(
                        status,
                        style: bold.copyWith(
                          fontSize: Fonts.sizeRegular,
                          color: widget.statusColor ?? colorsecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          Divider(height: 20, color: themed(0xFFECECEC)),
          PickupDropRoute(offer: offer, style: regular),
          Divider(height: 20, color: themed(0xFFECECEC)),
          Row(
            children: [
              metric(
                'Trip Distance',
                km == null ? '—' : '$prefix${TripOfferData.kmLabel(km)}',
              ),
              const SizedBox(width: 8),
              metric(
                'Total Time',
                minutes == null
                    ? '—'
                    : '${timed ? '' : prefix}'
                          '${TripOfferData.minutesLabel(minutes)}',
                end: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
