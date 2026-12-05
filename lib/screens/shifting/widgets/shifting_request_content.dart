import 'package:flutter/material.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../models/shifting_driver_data.dart';
import 'shifting_offer_countdown.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class ShiftingRequestContent extends StatelessWidget {
  const ShiftingRequestContent({
    super.key,
    required this.item,
    required this.isOffer,
  });
  final ShiftingDriverData item;
  final bool isOffer;
  @override
  Widget build(BuildContext context) {
    final offer = item.details;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TripPageHeader(
          title: isOffer ? offer.requestTitle : item.title,
          subtitle: isOffer ? 'New Request' : 'Shipment in Progress',
          showMuteAction: isOffer,
        ),
        const SizedBox(height: 18),
        if (isOffer) ...[
          ShiftingOfferCountdown(
            key: ValueKey('${item.key}:${item.requestId}'),
            expiresAt: item.expiresAt,
          ),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: themed(0xFFE9ECFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(CommonImages.New_request, width: 12, height: 12),
                  const SizedBox(width: 4),
                  // Long titles ("New Office Shifting Request") must not
                  // overflow narrow phones.
                  Flexible(
                    child: AppLocalizedText(
                      offer.requestBadge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorsecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        TripOfferFare(offer: offer),
        if (offer.collectLine.isNotEmpty)
          Center(
            child: AppLocalizedText(
              offer.collectLine,
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: colorregulartext,
              ),
            ),
          ),
        const SizedBox(height: 18),
        if (!item.home || item.raw['moveDate'] != null) ...[
          TripScheduleCard(label: offer.scheduledAtLabel),
          const SizedBox(height: 12),
        ],
        TripShipmentSummaryCard(
          key: const ValueKey('shifting-shipment-summary'),
          details: item.vehicleLabel,
          reference: item.raw['bookingReference']?.toString() ?? item.bookingId,
          status: isOffer ? 'New Request' : item.statusLabel,
        ),
        const SizedBox(height: 12),
        TripRouteCard(offer: offer),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                child: TripInfoTile(
                  icon: CommonImages.tabler_truck,
                  label: 'Vehicle',
                  value: item.vehicleLabel,
                ),
              ),
              if (item.home) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: TripInfoTile(
                    icon: CommonImages.goods_Box,
                    label: 'Goods',
                    value: offer.goodsType,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: TripInfoTile(
                  icon: CommonImages.Weigher,
                  label: 'Weight',
                  value: offer.weight,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TripInfoTile(
                  icon: CommonImages.User_Hands,
                  label: 'Loader',
                  value: '${offer.loaderCount} Req',
                ),
              ),
            ],
          ),
        ),
        if (offer.loaderDetails.isNotEmpty) ...[
          const SizedBox(height: 14),
          TripLoaderDetailsCard(offer: offer),
        ],
        if (!item.home && offer.gateAccess.isNotEmpty) ...[
          const SizedBox(height: 14),
          TripGateAccessCard(offer: offer),
        ],
        const SizedBox(height: 14),
        TripRequestSummaryCard(offer: offer),
        if (offer.mediaUrls.isNotEmpty) ...[
          const SizedBox(height: 16),
          TripMediaGallery(urls: offer.mediaUrls),
        ],
        if (offer.instructions.isNotEmpty) ...[
          const SizedBox(height: 12),
          TripInstructionCard(text: offer.instructions),
        ],
      ],
    );
  }
}
