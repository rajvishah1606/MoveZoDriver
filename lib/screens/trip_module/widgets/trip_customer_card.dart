part of 'trip_components.dart';

class TripCustomerCard extends StatelessWidget {
  const TripCustomerCard({
    super.key,
    required this.offer,
    this.currentStep = 2,
    this.tripId,
  });
  final TripOfferData offer;
  final int currentStep;
  final String? tripId;

  String get _statusLabel => switch (currentStep) {
    0 => 'Booked',
    1 => 'Assigned',
    2 => 'In Transit',
    3 => 'Arrived',
    _ => 'Delivered',
  };

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colorborder),
    ),
    child: Column(
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Container(
                width: 42,
                height: 42,
                color: iconSurface,
                child: offer.customerImage.isEmpty
                    ? AppIcon(
                        CommonImages.User,
                        color: colorsecondary,
                        size: 24,
                      )
                    : Image.network(
                        offer.customerImage,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => AppIcon(
                          CommonImages.User,
                          color: colorsecondary,
                          size: 24,
                        ),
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
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      AppIcon(
                        CommonImages.Star,
                        size: 11,
                        color: themed(0xFFFFB800),
                      ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: AppLocalizedText(
                          '${offer.customerRating}  ·  ${offer.vehicleType}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: Fonts.satoshiRegular,
                            fontSize: Fonts.sizeRegular,
                            color: colorRegularSubText,
                          ),
                        ),
                      ),
                    ],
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
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w600,
                    color: colorregulartext,
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: themed(0xFFE1F9DA),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: AppLocalizedText(
                    _statusLabel,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiMedium,
                      fontSize: Fonts.sizeRegular,
                      color: themed(0xFF27950D),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        Divider(height: 18, color: themed(0xFFF0F0F0)),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TripStopRow(
                    color: colorsecondary,
                    label: offer.pickupAddress,
                  ),
                  const SizedBox(height: 5),
                  _TripStopRow(
                    color: themed(0xFFFF3F46),
                    label: offer.dropAddress,
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: tripId == null
                  ? null
                  : () => dialCustomer(
                      context,
                      tripId: tripId!,
                      offerData: offer.raw,
                    ),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colorsecondary,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const AppIcon(
                  CommonImages.Phone,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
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
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: themedInk(0xFF191919),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const AppIcon(
                  CommonImages.Chat_Dots,
                  color: Colors.white,
                  size: 17,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: _RequestMetric(
                label: 'Pick-Up Time',
                value: offer.pickupTimeLabel,
                alignEnd: false,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: _RequestMetric(
                label: 'Trip Distance',
                value: offer.tripDistance,
                alignEnd: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        _TripProgress(currentStep: currentStep),
        if (offer.customerPhone.isNotEmpty) ...[
          Divider(height: 18, color: themed(0xFFF0F0F0)),
          Row(
            children: [
              const AppIcon(CommonImages.Phone, size: 15),
              const SizedBox(width: 7),
              AppLocalizedText(
                offer.customerPhone,
                translate: false,
                style: TextStyle(
                  fontFamily: Fonts.satoshiMedium,
                  color: colorregulartext,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}
