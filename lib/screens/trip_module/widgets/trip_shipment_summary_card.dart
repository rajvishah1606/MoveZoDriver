part of 'trip_components.dart';

/// "Summary of Shipment": the vehicle and shipment type on the left, the
/// booking reference with its status chip on the right.
class TripShipmentSummaryCard extends StatelessWidget {
  const TripShipmentSummaryCard({
    super.key,
    required this.details,
    required this.reference,
    required this.status,
  });

  /// e.g. "Pickup Truck • Up to 1500 kg • Shipment Type Instant".
  final String details;
  final String reference;
  final String status;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('trip-shipment-summary'),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'Summary of Shipment',
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 2),
                AppLocalizedText(
                  details,
                  translate: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Pinned to the right edge; a long reference or status shortens
        // instead of overflowing.
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 130),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (reference.isNotEmpty)
                AppLocalizedText(
                  reference,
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
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: themed(0xFFF0F3FF),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: AppLocalizedText(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w600,
                    color: colorsecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
