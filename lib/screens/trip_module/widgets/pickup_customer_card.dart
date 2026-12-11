part of 'trip_components.dart';

class PickupCustomerCard extends StatelessWidget {
  const PickupCustomerCard({
    super.key,
    required this.offer,
    this.tripId,
    this.currentStep = 1,
    this.statusLabel,
    this.showTimeAndStatus = true,
  });
  final TripOfferData offer;
  final String? tripId;
  final String? statusLabel;

  /// The status badge and the pick-up time (hidden on Direction to Pickup).
  final bool showTimeAndStatus;

  /// Uses the four-step pickup card scale (Delivered = 3).
  final int currentStep;

  @override
  Widget build(BuildContext context) {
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
    return Container(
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
                        offer.upToWeightLabel,
                      ].where((part) => part.isNotEmpty).join(' • '),
                      style: regular,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppLocalizedText(
                    offer.orderId,
                    translate: false,
                    style: bold,
                  ),
                  if (showTimeAndStatus) ...[
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: themed(0xFFDCF4D6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: AppLocalizedText(
                        statusLabel ?? 'On-Trip',
                        style: bold.copyWith(
                          fontSize: Fonts.sizeRegular,
                          color: themed(0xFF18AE00),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          Divider(height: 20, color: themed(0xFFECECEC)),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PickupDropRoute(offer: offer, style: regular),
                    if (showTimeAndStatus) ...[
                      const SizedBox(height: 3),
                      AppLocalizedText(
                        offer.isScheduled
                            ? offer.scheduledAtLabel
                            : offer.pickupDayTimeLabel,
                        style: regular,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                key: const ValueKey('pickup-call-customer'),
                onTap: tripId == null
                    ? null
                    : () => dialCustomer(
                        context,
                        tripId: tripId!,
                        offerData: offer.raw,
                      ),
                child: Container(
                  width: 34,
                  height: 34,
                  padding: EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    gradient: primaryGradient,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Image.asset(
                    CommonImages.Phone,
                    color: Colors.white,
                    height: 22,
                    width: 22,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: tripId == null
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TripChatScreen(
                            tripId: tripId!,
                            orderId: offer.orderId,
                          ),
                        ),
                      ),
                child: Container(
                  width: 34,
                  height: 34,
                  padding: EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: themedInk(0xFF202020),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Image.asset(
                    CommonImages.Chat_Dots,
                    color: Colors.white,
                    width: 22,
                    height: 22,
                  ),
                ),
              ),
            ],
          ),
          if (showTimeAndStatus) ...[
            Divider(height: 20, color: themed(0xFFECECEC)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Flexible + ellipsis keeps long labels (translations, narrow
                // phones) from overflowing the card.
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        'Pick-Up Time',
                        style: regular,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      AppLocalizedText(
                        offer.pickupTimeShown,
                        style: bold.copyWith(color: colorsecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AppLocalizedText(
                        'Trip Distance',
                        style: regular,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      AppLocalizedText(
                        offer.tripDistance,
                        style: bold.copyWith(color: colorsecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (showTimeAndStatus) ...[
            const SizedBox(height: 9),
            TripStatusTrack(step: currentStep, lastStep: 3),
            const SizedBox(height: 11),
            TripStepLabels(
              labels: const ['Booked', 'Assigned', 'In Transit', 'Delivered'],
              step: currentStep,
            ),
          ],
        ],
      ),
    );
  }
}

Widget _routeDot(Color color) => Container(
  width: 10,
  height: 10,
  margin: const EdgeInsets.symmetric(horizontal: 1),
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: color,
    border: Border.all(color: color.withValues(alpha: 0.25), width: 2.5),
  ),
);

class _DashedConnector extends CustomPainter {
  const _DashedConnector(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var y = 2.0; y < size.height - 2; y += 6) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, (y + 3).clamp(0, size.height - 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedConnector old) => old.color != color;
}

/// The app's standard route: pickup, every stop in order, then the drop, as
/// one timeline (a marker each, joined by a dashed line) with the full
/// address of each (Direction to Pick-up, Live Tracking, Payment, Order
/// Details). A finished stop shows a green tick.
class PickupDropRoute extends StatelessWidget {
  const PickupDropRoute({super.key, required this.offer, required this.style});
  final TripOfferData offer;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final stops = offer.deliveryStops;
    final rows = <_RouteRow>[
      _RouteRow(
        label: 'Pickup',
        address: offer.pickupAddress,
        marker: _routeDot(colorsecondary),
      ),
      for (final (index, stop) in stops.indexed)
        _RouteRow(
          label: 'trip_stop_label'.tr(args: ['${index + 1}']),
          address: stop.address,
          marker: stop.isDone
              ? Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: colorStatusGreen,
                )
              : _StopNumber(number: index + 1, active: stop.isArrived),
        ),
      _RouteRow(
        label: 'Drop',
        address: offer.dropAddress,
        marker: _routeDot(themed(0xFFFF3F46)),
      ),
    ];
    return Column(
      key: const ValueKey('pickup-route-connector'),
      children: [
        for (final (index, row) in rows.indexed)
          _RouteTile(
            row: row,
            style: style,
            first: index == 0,
            last: index == rows.length - 1,
          ),
      ],
    );
  }
}

class _RouteRow {
  const _RouteRow({
    required this.label,
    required this.address,
    required this.marker,
  });
  final String label;
  final String address;
  final Widget marker;
}

class _StopNumber extends StatelessWidget {
  const _StopNumber({required this.number, required this.active});
  final int number;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: active
          ? colorStatusAmber
          : colorStatusAmber.withValues(alpha: .15),
      border: Border.all(color: colorStatusAmber, width: 1.2),
    ),
    child: Text(
      '$number',
      style: TextStyle(
        fontSize: 10,
        height: 1,
        fontWeight: FontWeight.w700,
        color: active ? Colors.white : colorStatusAmber,
      ),
    ),
  );
}

class _RouteTile extends StatelessWidget {
  const _RouteTile({
    required this.row,
    required this.style,
    required this.first,
    required this.last,
  });
  final _RouteRow row;
  final TextStyle style;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final line = themed(0xFFD0D0D0);
    Widget connector(bool show) => Expanded(
      child: show
          ? CustomPaint(
              painter: _DashedConnector(line),
              size: const Size(18, double.infinity),
            )
          : const SizedBox.shrink(),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                const SizedBox(height: 2),
                SizedBox(height: 4, child: first ? null : _line(line)),
                Center(child: row.marker),
                connector(!last),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    row.label,
                    style: style.copyWith(
                      fontSize: (style.fontSize ?? 12) - 1,
                      color: colorRegularSubText,
                    ),
                  ),
                  const SizedBox(height: 1),
                  AppLocalizedText(
                    row.address,
                    translate: false,
                    style: style.copyWith(
                      color: colorregulartext,
                      fontWeight: FontWeight.w600,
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

  Widget _line(Color color) =>
      Center(child: Container(width: 1.5, color: color));
}
