part of 'trip_components.dart';

class TripInfoTile extends StatelessWidget {
  const TripInfoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final String icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    height: 38,
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    decoration: BoxDecoration(
      color: themed(0xFFFAFAFA),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(color: colorAppBarButtonBorder),
    ),
    child: Row(
      children: [
        Image.asset(icon, width: 18, height: 18),
        const SizedBox(width: 3),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  color: colorRegularSubText,
                  fontWeight: FontWeight.w500,
                  fontSize: Fonts.sizeCaption,
                  height: 1.2,
                ),
              ),
              AppLocalizedText(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  color: colorregulartext,
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
