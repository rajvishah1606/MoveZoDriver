part of 'trip_components.dart';

/// DA-08: the money on every trip offer popup (full screen and mini card).
/// "Pickup ₹X + Drop ₹Y =" above the total; the total in the largest font
/// (40px+), green. Without a pickup/drop split from the backend, the total
/// alone. Never hidden behind "details".
class TripFareTotal extends StatelessWidget {
  const TripFareTotal({super.key, required this.offer});

  final TripOfferData offer;

  static const totalFontSize = Fonts.sizeDisplay;

  /// Dark enough green for text on white (and its dark-mode counterpart).
  static Color get totalColor => colorStatusGreen;

  @override
  Widget build(BuildContext context) {
    final split = offer.fareSplit;
    final partStyle = TextStyle(
      fontSize: Fonts.sizeTitle,
      fontWeight: FontWeight.w600,
      color: colorregulartext,
    );
    return Column(
      key: const ValueKey('trip-fare-total'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (split != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppLocalizedText('fare_pickup'.tr(), style: partStyle),
                AppLocalizedText(
                  ' ₹${split.pickup}  +  ',
                  translate: false,
                  style: partStyle,
                ),
                AppLocalizedText('fare_drop'.tr(), style: partStyle),
                AppLocalizedText(
                  ' ₹${split.drop}  =',
                  translate: false,
                  style: partStyle,
                ),
              ],
            ),
          )
        else
          AppLocalizedText(
            'fare_total'.tr(),
            style: partStyle.copyWith(color: colorRegularSubText),
          ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: AppLocalizedText(
            '₹${offer.fare}',
            key: const ValueKey('trip-fare-total-amount'),
            translate: false,
            style: TextStyle(
              fontSize: totalFontSize,
              height: 1.15,
              fontWeight: FontWeight.w800,
              color: totalColor,
            ),
          ),
        ),
      ],
    );
  }
}
