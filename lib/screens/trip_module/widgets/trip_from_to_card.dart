part of 'trip_components.dart';

/// New Request's route, as designed: "From" and "To" boxes with a dashed
/// line between them, plus both legs of the trip: a "You" stop above, each
/// leg on the dashed line between two stops ("You → Pickup  2 km · 6 min",
/// "Pickup → Drop  9.7 km · 25 min") and the total under them. Without the
/// driver's distance only Pickup → Drop is shown.
class TripFromToCard extends StatelessWidget {
  const TripFromToCard({super.key, required this.offer});
  final TripOfferData offer;

  static String _km(double? km, String fallback) =>
      km == null ? fallback : TripOfferData.kmLabel(km).toUpperCase();

  @override
  Widget build(BuildContext context) {
    final toPickup = TripOfferData.legLabel(
      offer.pickupLegKm,
      offer.pickupLegMinutes,
    );
    final trip = TripOfferData.legLabel(offer.tripLegKm, offer.tripLegMinutes);
    final total = TripOfferData.legLabel(offer.totalKm, offer.totalMinutes);
    final showYou = toPickup.isNotEmpty;
    return Container(
      key: const ValueKey('trip-from-to-card'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          if (showYou) ...[
            const _FromToRow(
              key: ValueKey('from-to-you'),
              icon: Icons.my_location_rounded,
              label: 'You',
              address: 'Live Location',
            ),
            _LegDivider(
              key: const ValueKey('leg-to-pickup'),
              from: 'You',
              to: 'Pickup',
              value: toPickup,
            ),
          ],
          _FromToRow(
            key: const ValueKey('from-to-from'),
            color: RouteDot.pickup,
            label: 'From',
            address: offer.pickupAddress,
            metricLabel: 'Away',
            metric: _km(offer.pickupLegKm, offer.distance),
          ),
          _LegDivider(
            key: const ValueKey('leg-trip'),
            from: 'Pickup',
            to: 'Drop',
            value: trip.isEmpty ? offer.tripDistance : trip,
          ),
          // Between the pickup and the drop, as they are driven.
          TripExtraStops(
            addresses: offer.stopAddresses,
            padding: const EdgeInsets.only(bottom: 6),
          ),
          _FromToRow(
            key: const ValueKey('from-to-to'),
            color: RouteDot.drop,
            label: 'To',
            address: offer.dropAddress,
            metricLabel: 'Trip Distance',
            metric: _km(offer.tripLegKm, offer.tripDistance),
          ),
          if (showYou && total.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('route-total'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: themed(0xFFF0F3FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.route_rounded, size: 18, color: colorsecondary),
                  const SizedBox(width: 8),
                  AppLocalizedText(
                    'Total',
                    style: TextStyle(
                      fontFamily: Fonts.satoshiMedium,
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                  const Spacer(),
                  AppLocalizedText(
                    total,
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorsecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The design's dashed line between two stops, carrying that leg:
/// "You → Pickup  2 km · 6 min".
class _LegDivider extends StatelessWidget {
  const _LegDivider({
    super.key,
    required this.from,
    required this.to,
    required this.value,
  });

  final String from;
  final String to;
  final String value;

  @override
  Widget build(BuildContext context) {
    Widget dash() => Expanded(
      child: CustomPaint(
        size: const Size(double.infinity, 1),
        painter: _HorizontalDashPainter(colorAppBarButtonBorder),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          dash(),
          const SizedBox(width: 8),
          AppLocalizedText(
            '$from → $to',
            style: TextStyle(
              fontFamily: Fonts.satoshiMedium,
              fontSize: Fonts.sizeCaption,
              color: colorRegularSubText,
            ),
          ),
          const SizedBox(width: 6),
          AppLocalizedText(
            value,
            translate: false,
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w700,
              color: colorsecondary,
            ),
          ),
          const SizedBox(width: 8),
          dash(),
        ],
      ),
    );
  }
}

class _FromToRow extends StatelessWidget {
  const _FromToRow({
    super.key,
    this.icon,
    this.color,
    required this.label,
    required this.address,
    this.metricLabel,
    this.metric,
  });

  /// The driver's own place; pickup and drop show the route dot in [color].
  final IconData? icon;
  final Color? color;
  final String label;
  final String address;
  final String? metricLabel;
  final String? metric;

  @override
  Widget build(BuildContext context) {
    TextStyle small() => TextStyle(
      fontFamily: Fonts.satoshiRegular,
      fontSize: Fonts.sizeCaption,
      fontWeight: FontWeight.w500,
      color: colorRegularSubText,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: themed(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorAppBarButtonBorder),
      ),
      child: Row(
        children: [
          if (icon case final icon?)
            Icon(icon, size: 20, color: colorsecondary)
          else
            SizedBox(
              width: 20,
              child: Center(child: RouteDot(color ?? RouteDot.pickup)),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(label, style: small()),
                const SizedBox(height: 2),
                AppLocalizedText(
                  address,
                  translate: false,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiMedium,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w500,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ),
          if (metricLabel != null && metric != null) ...[
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppLocalizedText(metricLabel!, style: small()),
                const SizedBox(height: 2),
                AppLocalizedText(
                  metric!,
                  translate: false,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HorizontalDashPainter extends CustomPainter {
  const _HorizontalDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const dash = 8.0, gap = 5.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, 0),
        Offset((x + dash).clamp(0, size.width), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HorizontalDashPainter old) => old.color != color;
}
