part of 'trip_components.dart';

/// The request's two legs on one 3-stop line: You → Pickup (distance and
/// time to reach the pickup), then Pickup → Drop (the trip), with the total
/// under it.
class TripRouteCard extends StatelessWidget {
  const TripRouteCard({super.key, required this.offer});
  final TripOfferData offer;

  static final _you = themed(0xFF1648FF);
  static final _pickup = themed(0xFF1AA66A);
  static final _drop = themed(0xFFE53935);

  @override
  Widget build(BuildContext context) {
    final toPickup = TripOfferData.legLabel(
      offer.pickupLegKm,
      offer.pickupLegMinutes,
    );
    final trip = TripOfferData.legLabel(offer.tripLegKm, offer.tripLegMinutes);
    final total = TripOfferData.legLabel(offer.totalKm, offer.totalMinutes);
    // Without the driver's distance, only Pickup → Drop is shown.
    final showYou = toPickup.isNotEmpty;
    return Container(
      key: const ValueKey('trip-route-card'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          if (showYou) ...[
            _RouteStop(
              key: const ValueKey('route-you-row'),
              color: _you,
              icon: Icons.my_location_rounded,
              label: 'You',
              value: 'Your location',
              line: _LineStyle.dashed,
              lineColor: _you,
            ),
            _RouteLeg(
              key: const ValueKey('route-leg-to-pickup'),
              from: 'You',
              to: 'Pickup',
              value: toPickup,
              color: _you,
              line: _LineStyle.dashed,
            ),
          ],
          _RouteStop(
            key: const ValueKey('route-from-row'),
            color: _pickup,
            image: CommonImages.Map_Point,
            label: 'Pickup',
            value: offer.pickupAddress,
            line: _LineStyle.solid,
            lineColor: _pickup,
            lineAbove: showYou ? _LineStyle.dashed : null,
            lineAboveColor: _you,
          ),
          _RouteLeg(
            key: const ValueKey('route-leg-trip'),
            from: 'Pickup',
            to: 'Drop',
            value: trip.isEmpty ? offer.tripDistance : trip,
            color: _pickup,
            line: _LineStyle.solid,
          ),
          TripExtraStops(
            addresses: offer.stopAddresses,
            padding: const EdgeInsets.only(left: _markerColumn + 8, bottom: 6),
          ),
          _RouteStop(
            key: const ValueKey('route-to-row'),
            color: _drop,
            image: CommonImages.Map_Point,
            label: 'Drop',
            value: offer.dropAddress,
            lineAbove: _LineStyle.solid,
            lineAboveColor: _pickup,
          ),
          if (showYou && total.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('route-total'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: themed(0xFFF3F6FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.route_rounded, size: 18, color: _you),
                  const SizedBox(width: 8),
                  AppLocalizedText(
                    'Total',
                    style: TextStyle(
                      fontFamily: Fonts.satoshiMedium,
                      fontSize: Fonts.sizeBold,
                      color: colorRegularSubText,
                    ),
                  ),
                  const Spacer(),
                  AppLocalizedText(
                    total,
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold + 1,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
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

enum _LineStyle { solid, dashed }

/// The marker column's width; lines and markers are centred in it.
const double _markerColumn = 26;

/// A stop: marker, label and address, with the line continuing below (and
/// above) the marker.
class _RouteStop extends StatelessWidget {
  const _RouteStop({
    super.key,
    required this.color,
    this.icon,
    this.image,
    required this.label,
    required this.value,
    this.line,
    this.lineColor,
    this.lineAbove,
    this.lineAboveColor,
  });

  final Color color;
  final IconData? icon;

  /// From / To pin image; used instead of [icon].
  final String? image;
  final String label;
  final String value;
  final _LineStyle? line;
  final Color? lineColor;
  final _LineStyle? lineAbove;
  final Color? lineAboveColor;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: _markerColumn,
          child: Column(
            children: [
              SizedBox(
                height: 6,
                child: lineAbove == null
                    ? null
                    : _RouteLine(style: lineAbove!, color: lineAboveColor!),
              ),
              image != null
                  ? AppIcon(image!, size: 20, color: color)
                  : Icon(icon, size: 20, color: color),
              Expanded(
                child: line == null
                    ? const SizedBox.shrink()
                    : _RouteLine(style: line!, color: lineColor!),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  label,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeRegular,
                    height: 1.1,
                    color: colorRegularSubText,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  value,
                  translate: false,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiMedium,
                    fontSize: Fonts.sizeBold,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// A leg between two stops: "You → Pickup   2 km · 6 min".
class _RouteLeg extends StatelessWidget {
  const _RouteLeg({
    super.key,
    required this.from,
    required this.to,
    required this.value,
    required this.color,
    required this.line,
  });

  final String from;
  final String to;
  final String value;
  final Color color;
  final _LineStyle line;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: _markerColumn,
          child: _RouteLine(style: line, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AppLocalizedText(
                      '$from → $to',
                      translate: false,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiMedium,
                        fontSize: Fonts.sizeRegular + 0.5,
                        fontWeight: FontWeight.w600,
                        color: colorRegularSubText,
                      ),
                    ),
                  ),
                  AppLocalizedText(
                    value,
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// A vertical solid or dashed line, centred in its column.
class _RouteLine extends StatelessWidget {
  const _RouteLine({required this.style, required this.color});
  final _LineStyle style;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 2,
      child: style == _LineStyle.solid
          ? ColoredBox(color: color.withValues(alpha: 0.55))
          : CustomPaint(painter: _VerticalDashPainter(color)),
    ),
  );
}

class _VerticalDashPainter extends CustomPainter {
  const _VerticalDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..strokeWidth = size.width
      ..strokeCap = StrokeCap.round;
    const dash = 4.0;
    const gap = 4.0;
    final x = size.width / 2;
    for (var y = 0.0; y < size.height; y += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, (y + dash).clamp(0, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_VerticalDashPainter oldDelegate) =>
      oldDelegate.color != color;
}
