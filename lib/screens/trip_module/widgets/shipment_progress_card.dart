part of 'trip_components.dart';

class ShipmentProgressCard extends StatelessWidget {
  const ShipmentProgressCard({
    super.key,
    required this.offer,
    this.tripId,
    this.currentStep = 2,
    this.statusLabel,
    this.showTimeAndStatus = true,
  });
  final TripOfferData offer;
  final String? tripId;
  final int currentStep;
  final String? statusLabel;

  /// The status badge and the pick-up time (hidden on Live Tracking).
  final bool showTimeAndStatus;

  /// The server's `arrivalTime` as HH:mm in IST once there is one; before
  /// that, the pickup time.
  String get _timeShown {
    final arrival = offer.arrivalTimeLabel;
    return arrival.isEmpty || arrival == '—' ? offer.pickupTimeLabel : arrival;
  }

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
                        statusLabel ??
                            (currentStep >= 4
                                ? 'Delivered'
                                : currentStep == 3
                                ? 'Arrived'
                                : 'On-Trip'),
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
                    if (showTimeAndStatus) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppIcon(
                            CommonImages.Map_Point,
                            size: 14,
                            color: colorsecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: AppLocalizedText(
                              offer.pickupAddress,
                              translate: false,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: bold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(
                        key: const ValueKey('pickup-drop-connector'),
                        width: 14,
                        // Room between the two 2-line addresses.
                        height: 12,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: List.generate(
                            3,
                            (_) => Container(
                              width: 1.5,
                              height: 2,
                              decoration: BoxDecoration(
                                color: themed(0xFFD0D0D0),
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppIcon(
                            CommonImages.Map_Point,
                            size: 14,
                            color: themed(0xFFFF3F46),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: AppLocalizedText(
                              offer.dropAddress,
                              translate: false,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: bold,
                            ),
                          ),
                        ],
                      ),
                    ] else
                      PickupDropRoute(offer: offer, style: regular),
                    if (showTimeAndStatus) ...[
                      const SizedBox(height: 3),
                      AppLocalizedText(
                        offer.isScheduled
                            ? offer.scheduledAtLabel
                            : offer.pickupTimeLabel,
                        style: regular,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Opens the phone's default dialer with the customer's number.
              InkWell(
                key: const ValueKey('shipment-call-customer'),
                borderRadius: BorderRadius.circular(9),
                onTap: () => dialCustomer(
                  context,
                  tripId: tripId ?? '',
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
                    height: 22,
                    width: 22,
                  ),
                ),
              ),
            ],
          ),
          if (showTimeAndStatus) ...[
            Divider(height: 20, color: themed(0xFFECECEC)),
            Row(
              mainAxisAlignment: showTimeAndStatus
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.start,
              children: [
                // Flexible + ellipsis keeps long labels (translations, narrow
                // phones) from overflowing the card.
                if (showTimeAndStatus) ...[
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
                          _timeShown,
                          style: bold.copyWith(color: colorsecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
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
        ],
      ),
    );
  }
}
