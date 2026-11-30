part of 'trip_components.dart';

class TripRequestSummaryCard extends StatelessWidget {
  const TripRequestSummaryCard({
    super.key,
    required this.offer,
    this.showCustomer = true,
  });

  final TripOfferData offer;

  /// Off on a request the driver hasn't accepted: no photo, name or rating.
  final bool showCustomer;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        Row(
          children: [
            if (showCustomer) ...[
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
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      offer.customerName,
                      translate: false,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                          size: 12,
                          color: themed(0xFFFFB800),
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: AppLocalizedText(
                            offer.customerRating,
                            translate: false,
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
              const SizedBox(width: 10),
            ],
            Container(
              width: 34,
              height: 34,
              padding: EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: iconSurface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.asset(
                CommonImages.Payment_Tyoe,
                height: 17,
                width: 17,
                color: colorsecondary,
              ),
            ),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'Payment Type',
                  style: TextStyle(
                    fontFamily: Fonts.satoshiMedium,
                    color: colorRegularSubText,
                    fontSize: Fonts.sizeRegular,
                  ),
                ),
                AppLocalizedText(
                  offer.paymentMethod,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                    fontSize: Fonts.sizeBold,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 9),
        Container(height: 1, color: colorAppBarButtonBorder),
        const SizedBox(height: 8),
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
        const SizedBox(height: 10),
        RequestTripProgress(
          status:
              offer.raw['tripStatus']?.toString() ??
              offer.raw['status']?.toString(),
        ),
        const SizedBox(height: 2),
      ],
    ),
  );
}
