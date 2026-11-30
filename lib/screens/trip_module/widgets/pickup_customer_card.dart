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
                        offer.pickupTimeLabel,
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

/// The app's standard pickup and drop addresses: a dot each, joined by a
/// dashed line (Direction to Pick-up, Live Tracking, Payment, Order Details).
class PickupDropRoute extends StatelessWidget {
  const PickupDropRoute({super.key, required this.offer, required this.style});
  final TripOfferData offer;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = style.copyWith(color: colorregulartext);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: const ValueKey('pickup-route-connector'),
            width: 12,
            child: Column(
              children: [
                const SizedBox(height: 3),
                _routeDot(colorsecondary),
                Expanded(
                  child: CustomPaint(
                    painter: _DashedConnector(themed(0xFFD0D0D0)),
                    size: const Size(12, double.infinity),
                  ),
                ),
                _routeDot(themed(0xFFFF3F46)),
                const SizedBox(height: 3),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  offer.pickupAddress,
                  translate: false,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text,
                ),
                TripExtraStops(
                  addresses: offer.stopAddresses,
                  padding: const EdgeInsets.only(top: 8),
                ),
                const SizedBox(height: 10),
                AppLocalizedText(
                  offer.dropAddress,
                  translate: false,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
